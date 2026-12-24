//! Per-table import helpers used by [`crate::import_json::import_godot_json_save`].

use serde::de::DeserializeOwned;
use serde_json::{Map, Value};
use sim_core::{
    AuctionId, EventId, ItemId, OrdMap, PersonId, RegionId, SectId, SimError, SimResult, TieId,
};
use sim_data::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventMetaRecord, EventRecord,
    EventStoryRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord, RegionRecord,
    SectRecord, StandingRecord, TieRecord,
};

use crate::hydrate_godot::{CompactionPools, hydrate_event, hydrate_item, hydrate_person};
use crate::import_keys::{
    AUCTION_KEYS, EVENT_FLAG_KEYS, EVENT_FOLLOWUP_KEYS, EVENT_KEYS, EVENT_STORY_KEYS,
    GREAT_PROJECT_KEYS, ITEM_KEYS, PERSON_KEYS, PLACE_KEYS, PROVINCE_KEYS, QUEST_BOARD_KEYS,
    RATING_KEYS, REGION_KEYS, SECT_KEYS, STANDING_KEYS, TIE_KEYS, audit_unknown_keys,
};
use crate::ledger::{Holder, MarketKey};
use crate::world_db::{WorldDb, parse_prefixed_id};

pub fn decode_rec<T: DeserializeOwned>(
    table: &str,
    key: &str,
    obj: Map<String, Value>,
) -> SimResult<T> {
    serde_json::from_value(Value::Object(obj)).map_err(|err| SimError::SaveCorrupt {
        reason: format!("failed to decode {table}[{key}]: {err}"),
    })
}

pub fn import_money_table(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        if let Some(rest) = key.strip_prefix("pool:") {
            let bal = obj.get("balance").and_then(Value::as_f64).unwrap_or(0.0);
            db.ledger
                .seed_balance(&Holder::Pool(MarketKey(rest.to_owned())), bal);
        } else if let Some(rest) = key.strip_prefix("stash:") {
            let bal = obj.get("balance").and_then(Value::as_f64).unwrap_or(0.0);
            db.ledger
                .seed_balance(&Holder::Stash(MarketKey(rest.to_owned())), bal);
        } else if key == "m_books" {
            season_start_m = obj
                .get("season_start_m")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            player_net = obj.get("player_net").and_then(Value::as_f64).unwrap_or(0.0);
            copy_f64_map(obj.get("minted"), &mut minted);
            copy_f64_map(obj.get("burned"), &mut burned);
            copy_f64_map(obj.get("moved"), &mut moved);
        } else if key == "m_stipends" {
            copy_f64_map(obj.get("by_sect"), &mut stipends);
        } else {
            unconsumed.push(format!("db.tables.money.{key}"));
        }
    }
    db.ledger
        .seed_books(season_start_m, player_net, minted, burned, moved);
    db.ledger.seed_stipends(stipends);
    Ok(())
}

pub fn import_people(
    db: &mut WorldDb,
    table: Map<String, Value>,
    player_id: Option<PersonId>,
    pools: &CompactionPools,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: PersonId = key.parse()?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("people[{key}] must be an object"),
            });
        };
        hydrate_person(&mut obj, pools)?;
        let lt = obj
            .remove("linh_thach")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.0);
        if player_id == Some(id) {
            db.ledger.seed_balance(&Holder::Player, lt);
        } else {
            db.ledger.seed_balance(&Holder::Npc(id), lt);
        }
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            PERSON_KEYS,
            &format!("people.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: PersonRecord = decode_rec("people", &key, obj)?;
        rec.extras = extras;
        db.people.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_sects(
    db: &mut WorldDb,
    table: Map<String, Value>,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id: SectId = key.parse()?;
        let Value::Object(mut obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("sects[{key}] must be an object"),
            });
        };
        let treasury = obj
            .remove("treasury")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.0);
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
        rec.extras = extras;
        db.sects.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_items(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        hydrate_item(&mut obj, pools);
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            ITEM_KEYS,
            &format!("items.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: ItemRecord = decode_rec("items", &key, obj)?;
        rec.extras = extras;
        db.items.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_places(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        rec.extras = extras;
        db.places.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_regions(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        rec.extras = extras;
        db.regions.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_provinces(
    db: &mut WorldDb,
    table: Map<String, Value>,
    unconsumed: &mut Vec<String>,
) -> SimResult<()> {
    for (key, val) in table {
        let id = parse_prefixed_id("v", &key).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "v",
            raw: key.clone(),
        })?;
        let Value::Object(obj) = val else {
            return Err(SimError::SaveCorrupt {
                reason: format!("provinces[{key}] must be an object"),
            });
        };
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            PROVINCE_KEYS,
            &format!("provinces.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: ProvinceRecord = decode_rec("provinces", &key, obj)?;
        rec.extras = extras;
        db.provinces.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_ties(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        rec.extras = extras;
        db.ties.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_events(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        hydrate_event(&mut obj, ev_tk);
        let mut extras = OrdMap::new();
        audit_unknown_keys(
            &obj,
            EVENT_KEYS,
            &format!("events.{key}"),
            &mut extras,
            unconsumed,
        );
        let mut rec: EventRecord = decode_rec("events", &key, obj)?;
        rec.extras = extras;
        db.events.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_auctions(
    db: &mut WorldDb,
    table: Map<String, Value>,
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
        rec.extras = extras;
        db.auctions.insert_with_id(id, rec);
    }
    Ok(())
}

pub fn import_misc_tables(
    db: &mut WorldDb,
    tables: &mut Map<String, Value>,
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
        rec.extras = extras;
        db.standing.insert(key, rec);
    }
    for (key, val) in take_table(tables, "markets")? {
        db.markets.insert(
            key.clone(),
            MarketRecord {
                id: key,
                fields: obj_to_ordmap(val),
            },
        );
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
        rec.extras = extras;
        db.event_store.stories.insert(key, rec);
    }
    for (key, val) in take_table(tables, "event_meta")? {
        db.event_store.meta.insert(
            key.clone(),
            EventMetaRecord {
                id: key,
                fields: obj_to_ordmap(val),
            },
        );
    }
    for (key, val) in take_table(tables, "quests")? {
        db.quests.insert(
            key.clone(),
            QuestRecord {
                id: key,
                fields: obj_to_ordmap(val),
            },
        );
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
        rec.extras = extras;
        db.quest_boards.insert(key, rec);
    }
    for (key, val) in take_table(tables, "quest_meta")? {
        db.quest_meta.insert(
            key.clone(),
            QuestMetaRecord {
                id: key,
                fields: obj_to_ordmap(val),
            },
        );
    }
    import_world_named(db, take_table(tables, "world")?, unconsumed);
    Ok(())
}

/// Applies persisted `db.next_ids` monotonic floors to every typed [`sim_core::Table`].
pub fn apply_next_id_floors(db: &mut WorldDb) {
    for (table, &floor) in db.next_ids.iter() {
        match table.as_str() {
            "people" => db.people.set_next_id_floor(floor),
            "items" => db.items.set_next_id_floor(floor),
            "sects" => db.sects.set_next_id_floor(floor),
            "places" => db.places.set_next_id_floor(floor),
            "regions" => db.regions.set_next_id_floor(floor),
            "provinces" => db.provinces.set_next_id_floor(floor),
            "events" => db.events.set_next_id_floor(floor),
            "ties" => db.ties.set_next_id_floor(floor),
            "auctions" => db.auctions.set_next_id_floor(floor),
            _ => {}
        }
    }
}

pub fn take_table(tables: &mut Map<String, Value>, name: &str) -> SimResult<Map<String, Value>> {
    match tables.remove(name) {
        Some(Value::Object(m)) => Ok(m),
        None => Ok(Map::new()),
        Some(_) => Err(SimError::SaveCorrupt {
            reason: format!("db.tables.{name} must be an object"),
        }),
    }
}

fn import_world_named(db: &mut WorldDb, table: Map<String, Value>, unconsumed: &mut Vec<String>) {
    for (key, val) in table {
        let m = obj_to_ordmap(val);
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
            "w_world_ledgers" => db.world.w_world_ledgers = Some(m),
            "w_scripted_events" => db.world.w_scripted_events = Some(m),
            other => {
                unconsumed.push(format!("db.tables.world.{other}"));
                db.world.extras.insert(other.to_owned(), m);
            }
        }
    }
}

fn obj_to_ordmap(val: Value) -> OrdMap<String, Value> {
    let mut out = OrdMap::new();
    if let Value::Object(map) = val {
        for (k, v) in map {
            out.insert(k, v);
        }
    }
    out
}

fn copy_f64_map(val: Option<&Value>, dst: &mut OrdMap<String, f64>) {
    if let Some(Value::Object(map)) = val {
        for (k, v) in map {
            if let Some(f) = v.as_f64() {
                dst.insert(k.clone(), f);
            }
        }
    }
}
