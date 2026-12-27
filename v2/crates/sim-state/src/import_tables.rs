//! Per-table import helpers used by [`crate::import_json::import_godot_json_save`].

use serde::de::DeserializeOwned;
use serde_json::{Map, Value};
use sim_core::{
    AuctionId, EventId, IdKey, ItemId, OrdMap, PersonId, RegionId, SectId, SimError, SimResult,
    TieId,
};
use sim_data::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventMetaRecord, EventRecord,
    EventStoryRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord, RegionRecord,
    SectRecord, StandingRecord, TieRecord,
};

#[path = "import_tables_norm.rs"]
mod norm;
#[path = "import_tables_v1_compat.rs"]
mod v1_compat;

use crate::hydrate_godot::{CompactionPools, hydrate_event, hydrate_item, hydrate_person};
use crate::import_json::{RawTable, RawTables};
use crate::import_keys::{
    AUCTION_KEYS, EVENT_FLAG_KEYS, EVENT_FOLLOWUP_KEYS, EVENT_KEYS, EVENT_STORY_KEYS,
    GREAT_PROJECT_KEYS, ITEM_EXTRAS_KEYS, ITEM_KEYS, PERSON_EXTRAS_KEYS, PERSON_KEYS, PLACE_KEYS,
    PROVINCE_KEYS, QUEST_BOARD_KEYS, RATING_KEYS, REGION_KEYS, SECT_KEYS, STANDING_KEYS, TIE_KEYS,
    audit_object_keys, audit_unknown_keys,
};
use crate::ledger::{Holder, MarketKey};
use crate::world_db::{WorldDb, parse_prefixed_id};
pub(crate) use norm::normalize_v1_market_classes;
use norm::{
    check_id_bound, check_optional_id_str, check_record_id, currency, currency_map,
    hydrate_world_ledgers_eras, insert_row, normalize_v1_province_buildings, obj_to_ordmap,
};

pub fn decode_rec<T: DeserializeOwned>(
    table: &str,
    key: &str,
    obj: Map<String, Value>,
) -> SimResult<T> {
    serde_json::from_value(Value::Object(obj)).map_err(|err| SimError::SaveCorrupt {
        reason: format!("failed to decode {table}[{key}]: {err}"),
    })
}

pub(crate) fn import_money_table(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    let mut season_start_m = 0.0;
    let mut player_net = 0.0;
    let mut minted = OrdMap::new();
    let mut burned = OrdMap::new();
    let mut moved = OrdMap::new();
    let mut stipends = OrdMap::new();

    for (key, val) in table {
        let Some(obj) = val.as_object() else {
            return Err(SimError::SaveCorrupt {
                reason: format!("money[{key}] must be an object"),
            });
        };
        check_optional_id_str("money", &key, obj.get("id"))?;
        if let Some(rest) = key.strip_prefix("pool:") {
            if rest.is_empty() {
                return Err(SimError::SaveCorrupt {
                    reason: "money key 'pool:' has empty market key".to_owned(),
                });
            }
            audit_object_keys(
                obj,
                &["id", "balance"],
                &format!("db.tables.money.{key}"),
                unconsumed,
            );
            let bal = currency(obj.get("balance"), &format!("money[{key}].balance"))?;
            db.ledger
                .seed_balance(&Holder::Pool(MarketKey(rest.to_owned())), bal);
        } else if let Some(rest) = key.strip_prefix("stash:") {
            if rest.is_empty() {
                return Err(SimError::SaveCorrupt {
                    reason: "money key 'stash:' has empty market key".to_owned(),
                });
            }
            audit_object_keys(
                obj,
                &["id", "balance"],
                &format!("db.tables.money.{key}"),
                unconsumed,
            );
            let bal = currency(obj.get("balance"), &format!("money[{key}].balance"))?;
            db.ledger
                .seed_balance(&Holder::Stash(MarketKey(rest.to_owned())), bal);
        } else if key == "m_books" {
            audit_object_keys(
                obj,
                &[
                    "id",
                    "season_start_m",
                    "player_net",
                    "minted",
                    "burned",
                    "moved",
                ],
                "db.tables.money.m_books",
                unconsumed,
            );
            season_start_m = currency(obj.get("season_start_m"), "m_books.season_start_m")?;
            player_net = currency(obj.get("player_net"), "m_books.player_net")?;
            minted = currency_map(obj.get("minted"), "m_books.minted")?;
            burned = currency_map(obj.get("burned"), "m_books.burned")?;
            moved = currency_map(obj.get("moved"), "m_books.moved")?;
        } else if key == "m_stipends" {
            audit_object_keys(
                obj,
                &["id", "by_sect"],
                "db.tables.money.m_stipends",
                unconsumed,
            );
            stipends = currency_map(obj.get("by_sect"), "m_stipends.by_sect")?;
        } else {
            unconsumed.push(format!("db.tables.money.{key}"));
        }
    }
    db.ledger
        .seed_books(season_start_m, player_net, minted, burned, moved);
    db.ledger.seed_stipends(stipends);
    Ok(())
}

pub(crate) fn import_people(
    db: &mut WorldDb,
    table: RawTable,
    player_id: Option<PersonId>,
    abs_season: i64,
    pools: &CompactionPools,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    let mut tech_pool: OrdMap<
        String,
        Vec<std::sync::Arc<sim_data::records_entities::PersonTechDefRecord>>,
    > = OrdMap::new();
    for (key, val) in table {
        let id: PersonId = key.parse()?;
        check_id_bound(&key, id.get())?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("people[{key}] must be an object"),
            });
        };
        hydrate_person(&mut obj, pools)?;
        v1_compat::normalize_v1_agent_travel(&mut obj, abs_season);
        let lt = currency(
            obj.remove("linh_thach").as_ref(),
            &format!("people[{key}].linh_thach"),
        )?;
        if !lt.is_finite() || lt < -1e-6 {
            return Err(SimError::SaveCorrupt {
                reason: format!("people[{key}].linh_thach must be finite and >= 0, got {lt}"),
            });
        }
        let lt = lt.max(0.0);
        let is_alive = match obj.get("alive") {
            None => {
                obj.insert("alive".to_owned(), Value::Bool(true));
                true
            }
            Some(Value::Bool(b)) => *b,
            Some(other) => {
                return Err(SimError::SaveCorrupt {
                    reason: format!("people[{key}].alive must be a bool, got {other}"),
                });
            }
        };
        if player_id == Some(id) {
            db.ledger.seed_balance(&Holder::Player, lt);
        } else if is_alive {
            db.ledger.seed_balance(&Holder::Npc(id), lt);
        } else {
            // Match v1 `money_in_world()` (`living_raw()`): dead prior-player/NPC history purses stay out of M.
            db.ledger.seed_balance(&Holder::Npc(id), 0.0);
        }
        let mut extras = OrdMap::new();
        for &ek in PERSON_EXTRAS_KEYS {
            if let Some(v) = obj.remove(ek) {
                extras.insert(ek.to_owned(), v);
            }
        }
        audit_unknown_keys(
            &obj,
            PERSON_KEYS,
            &format!("people.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: PersonRecord = decode_rec("people", &key, obj)?;
        for (_, tv) in rec.techniques.iter_mut() {
            if let Some(def) = tv.def.as_ref() {
                if let Some(bucket) = tech_pool.get_mut(&def.tech_id) {
                    if let Some(shared) = bucket.iter().find(|c| c.as_ref() == def.as_ref()) {
                        tv.def = Some(std::sync::Arc::clone(shared));
                    } else {
                        bucket.push(std::sync::Arc::clone(def));
                    }
                } else {
                    tech_pool.insert(def.tech_id.clone(), vec![std::sync::Arc::clone(def)]);
                }
            }
        }
        check_record_id("people", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.people, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_sects(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: SectId = key.parse()?;
        check_id_bound(&key, id.get())?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("sects[{key}] must be an object"),
            });
        };
        let treasury = currency(
            obj.remove("treasury").as_ref(),
            &format!("sects[{key}].treasury"),
        )?;
        db.ledger.seed_balance(&Holder::Sect(id), treasury);
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            SECT_KEYS,
            &format!("sects.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: SectRecord = decode_rec("sects", &key, obj)?;
        check_record_id("sects", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.sects, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_items(
    db: &mut WorldDb,
    table: RawTable,
    pools: &CompactionPools,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: ItemId = key.parse()?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("items[{key}] must be an object"),
            });
        };
        hydrate_item(&mut obj, pools)?;
        let mut extras = OrdMap::new();
        for &ek in ITEM_EXTRAS_KEYS {
            if let Some(v) = obj.remove(ek) {
                extras.insert(ek.to_owned(), v);
            }
        }
        audit_unknown_keys(
            &obj,
            ITEM_KEYS,
            &format!("items.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: ItemRecord = decode_rec("items", &key, obj)?;
        check_record_id("items", &key, &rec.id)?;
        v1_compat::normalize_imported_item(&mut rec);
        rec.extras = extras;
        insert_row(&mut db.items, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_places(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id = parse_prefixed_id("l", &key).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "l",
            raw: key.clone(),
        })?;
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("places[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            PLACE_KEYS,
            &format!("places.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: PlaceRecord = decode_rec("places", &key, obj)?;
        check_record_id("places", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.places, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_regions(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: RegionId = key.parse()?;
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("regions[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            REGION_KEYS,
            &format!("regions.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: RegionRecord = decode_rec("regions", &key, obj)?;
        check_record_id("regions", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.regions, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_provinces(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id = parse_prefixed_id("v", &key).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "v",
            raw: key.clone(),
        })?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("provinces[{key}] must be an object"),
            });
        };
        normalize_v1_province_buildings(&mut obj);
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            PROVINCE_KEYS,
            &format!("provinces.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: ProvinceRecord = decode_rec("provinces", &key, obj)?;
        check_record_id("provinces", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.provinces, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_ties(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: TieId = key.parse()?;
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("ties[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            TIE_KEYS,
            &format!("ties.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: TieRecord = decode_rec("ties", &key, obj)?;
        check_record_id("ties", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.ties, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_events(
    db: &mut WorldDb,
    table: RawTable,
    ev_tk: &[Value],
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: EventId = key.parse()?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("events[{key}] must be an object"),
            });
        };
        hydrate_event(&mut obj, ev_tk)?;
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            EVENT_KEYS,
            &format!("events.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: EventRecord = decode_rec("events", &key, obj)?;
        check_record_id("events", &key, &rec.id)?;
        rec.extras = extras;
        insert_row(&mut db.events, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_auctions(
    db: &mut WorldDb,
    table: RawTable,
    player_id: Option<PersonId>,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: AuctionId = parse_prefixed_id("c", &key).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "c",
            raw: key.clone(),
        })?;
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("auctions[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            AUCTION_KEYS,
            &format!("auctions.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: AuctionRecord = decode_rec("auctions", &key, obj)?;
        check_record_id("auctions", &key, &rec.id)?;
        v1_compat::dedup_imported_auction_lot_ids(&mut rec);
        v1_compat::seed_imported_auction_escrow(db, &key, &mut rec, player_id)?;
        rec.extras = extras;
        insert_row(&mut db.auctions, &key, id, rec)?;
    }
    Ok(())
}

pub(crate) fn import_misc_tables(
    db: &mut WorldDb,
    tables: &mut RawTables,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in take_table(tables, "ratings")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("ratings[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            RATING_KEYS,
            &format!("ratings.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: RatingRecord = decode_rec("ratings", &key, obj)?;
        check_record_id("ratings", &key, &rec.id)?;
        rec.extras = extras;
        db.ratings.insert(key, rec);
    }
    for (key, val) in take_table(tables, "standing")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("standing[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            STANDING_KEYS,
            &format!("standing.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: StandingRecord = decode_rec("standing", &key, obj)?;
        check_record_id("standing", &key, &rec.id)?;
        rec.extras = extras;
        db.standing.insert(key, rec);
    }
    for (key, val) in take_table(tables, "markets")? {
        let mut fields = obj_to_ordmap(val, &format!("markets[{key}]"))?;
        check_optional_id_str("markets", &key, fields.get("id"))?;
        if let Some(sid) = key.strip_prefix("mk:") {
            if sid.is_empty() {
                return Err(SimError::SaveCorrupt {
                    reason: "markets key 'mk:' has empty market key".to_owned(),
                });
            }
            normalize_v1_market_classes(&mut fields);
            if let Some(floor_val) = fields.get("pool_reserve_floor")
                && !floor_val.is_null()
            {
                let floor = currency(
                    Some(floor_val),
                    &format!("markets[{key}].pool_reserve_floor"),
                )?;
                if !floor.is_finite() || floor < 0.0 {
                    return Err(SimError::SaveCorrupt {
                        reason: format!(
                            "markets[{key}].pool_reserve_floor must be finite and >= 0.0, got {floor}"
                        ),
                    });
                }
                db.ledger
                    .set_pool_reserve_floor(MarketKey(sid.to_owned()), floor);
            }
        }
        db.markets
            .insert(key.clone(), MarketRecord { fields, id: key });
    }
    for (key, val) in take_table(tables, "great_projects")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("great_projects[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            GREAT_PROJECT_KEYS,
            &format!("great_projects.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: GreatProjectRecord = decode_rec("great_projects", &key, obj)?;
        check_record_id("great_projects", &key, &rec.id)?;
        rec.extras = extras;
        db.great_projects.insert(key, rec);
    }
    for (key, val) in take_table(tables, "event_flags")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("event_flags[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            EVENT_FLAG_KEYS,
            &format!("event_flags.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: EventFlagRecord = decode_rec("event_flags", &key, obj)?;
        check_record_id("event_flags", &key, &rec.id)?;
        rec.extras = extras;
        db.event_store.flags.insert(key, rec);
    }
    for (key, val) in take_table(tables, "event_followups")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("event_followups[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            EVENT_FOLLOWUP_KEYS,
            &format!("event_followups.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: EventFollowupRecord = decode_rec("event_followups", &key, obj)?;
        check_record_id("event_followups", &key, &rec.id)?;
        rec.extras = extras;
        db.event_store.followups.insert(key, rec);
    }
    for (key, val) in take_table(tables, "event_stories")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("event_stories[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            EVENT_STORY_KEYS,
            &format!("event_stories.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: EventStoryRecord = decode_rec("event_stories", &key, obj)?;
        check_record_id("event_stories", &key, &rec.id)?;
        rec.extras = extras;
        db.event_store.stories.insert(key, rec);
    }
    for (key, val) in take_table(tables, "event_meta")? {
        let fields = obj_to_ordmap(val, &format!("event_meta[{key}]"))?;
        check_optional_id_str("event_meta", &key, fields.get("id"))?;
        db.event_store
            .meta
            .insert(key.clone(), EventMetaRecord { fields, id: key });
    }
    for (key, val) in take_table(tables, "quests")? {
        let fields = obj_to_ordmap(val, &format!("quests[{key}]"))?;
        check_optional_id_str("quests", &key, fields.get("id"))?;
        db.quests
            .insert(key.clone(), QuestRecord { fields, id: key });
    }
    for (key, val) in take_table(tables, "quest_boards")? {
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("quest_boards[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            QUEST_BOARD_KEYS,
            &format!("quest_boards.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: QuestBoardRecord = decode_rec("quest_boards", &key, obj)?;
        check_record_id("quest_boards", &key, &rec.id)?;
        rec.extras = extras;
        db.quest_boards.insert(key, rec);
    }
    for (key, val) in take_table(tables, "quest_meta")? {
        let fields = obj_to_ordmap(val, &format!("quest_meta[{key}]"))?;
        check_optional_id_str("quest_meta", &key, fields.get("id"))?;
        db.quest_meta
            .insert(key.clone(), QuestMetaRecord { fields, id: key });
    }
    import_world_named(db, take_table(tables, "world")?, unconsumed)
}

pub(crate) fn take_table(tables: &mut RawTables, name: &str) -> SimResult<RawTable> {
    tables.take(name)
}

fn import_world_named(
    db: &mut WorldDb,
    table: RawTable,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let mut m = obj_to_ordmap(val, &format!("world[{key}]"))?;
        check_optional_id_str("world", &key, m.get("id"))?;
        match key.as_str() {
            "w_clock" => db.world.w_clock = Some(m),
            "w_meta" => db.world.w_meta = Some(m),
            "w_wars" => db.world.w_wars = Some(m),
            "w_npc_arcs" => db.world.w_npc_arcs = Some(m),
            "w_tie_queue" => db.world.w_tie_queue = Some(m),
            "w_tie_rows" => db.world.w_tie_rows = Some(m),
            "w_cast_life" => db.world.w_cast_life = Some(m),
            "w_abode_npcs" => db.world.w_abode_npcs = Some(m),
            "w_observer_state" => db.world.w_observer_state = Some(m),
            "w_storyteller_rules" => db.world.w_storyteller_rules = Some(m),
            "w_talent" => db.world.w_talent = Some(m),
            "w_world_ledgers" => {
                hydrate_world_ledgers_eras(&mut m);
                db.world.w_world_ledgers = Some(m);
            }
            "w_scripted_events" => db.world.w_scripted_events = Some(m),
            "w_succession_escrow"
            | "w_evergreen_cycles"
            | "w_living_eras"
            | "w_loans"
            | "w_manual_leaks"
            | "w_par_manuals"
            | "w_ties"
            | "w_codex"
            | "w_lives"
            | "w_followups" => {
                db.world.extras.insert(key, m);
            }
            other => {
                unconsumed.push(format!("db.tables.world.{other}"));
                db.world.extras.insert(other.to_owned(), m);
            }
        }
    }
    Ok(())
}
