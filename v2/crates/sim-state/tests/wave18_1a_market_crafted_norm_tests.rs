//! Wave 18 Sub-Lane `1A-state` regression tests for `RC18-1A-01` (`IC-W18-M1-01`).

use std::io::Read;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::OrdMap;
use sim_data::MarketRecord;
use sim_state::{WorldDb, import_godot_json_save, normalize_world_empty_sentinels};

fn y200_bytes() -> Result<Vec<u8>, std::io::Error> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&path)?;
    let mut bytes = Vec::new();
    file.read_to_end(&mut bytes)?;
    Ok(bytes)
}

fn bucket_entry<'a>(
    db: &'a WorldDb,
    market_key: &str,
    bucket: &str,
    entry_key: &str,
) -> Option<&'a serde_json::Map<String, Value>> {
    db.markets
        .get(market_key)?
        .fields
        .get(bucket)?
        .as_object()?
        .get(entry_key)?
        .as_object()
}

#[test]
fn y200_import_normalizes_all_seven_markets_crafted_stock_to_s() {
    let bytes = y200_bytes().expect("read y200_prestate.json");
    let imported = import_godot_json_save(&bytes).expect("import y200");
    let db = &imported.db;

    for idx in 1..=7 {
        let mk_key = format!("mk:s{idx}");
        let mk = db.markets.get(&mk_key).expect("active market exists");
        let crafted = mk
            .fields
            .get("crafted")
            .and_then(Value::as_object)
            .expect("crafted object exists");
        assert_eq!(
            crafted.len(),
            14,
            "{mk_key}.crafted must contain all 14 crafted classes"
        );
        let stock_remaining = crafted
            .values()
            .filter(|v| v.as_object().is_some_and(|o| o.contains_key("stock")))
            .count();
        assert_eq!(
            stock_remaining, 0,
            "{mk_key}.crafted must have 0 remaining 'stock' keys"
        );
        let supply_last_count = crafted
            .values()
            .filter(|v| v.as_object().is_some_and(|o| o.contains_key("supply_last")))
            .count();
        assert_eq!(
            supply_last_count, 14,
            "{mk_key}.crafted must have 14/14 'supply_last' keys"
        );

        let classes = mk
            .fields
            .get("classes")
            .and_then(Value::as_object)
            .expect("classes object exists");
        assert_eq!(
            classes
                .values()
                .filter(|v| v.as_object().is_some_and(|o| o.contains_key("stock")))
                .count(),
            0,
            "{mk_key}.classes must have 0 remaining 'stock' keys"
        );
    }

    let art2 = bucket_entry(db, "mk:s1", "crafted", "artifact2").expect("mk:s1.crafted.artifact2");
    assert!(!art2.contains_key("stock"));
    assert_eq!(art2.get("s").and_then(Value::as_f64), Some(0.0));
    let art2_supply_last = art2
        .get("supply_last")
        .and_then(Value::as_f64)
        .expect("artifact2.supply_last");
    assert!(
        (art2_supply_last - 102.006_884).abs() < 1e-4,
        "artifact2.supply_last={art2_supply_last}"
    );
    let art2_d_last = art2
        .get("d_last")
        .and_then(Value::as_f64)
        .expect("artifact2.d_last");
    assert!(
        (art2_d_last - 176.690_865).abs() < 1e-4,
        "artifact2.d_last={art2_d_last}"
    );

    let pill1 = bucket_entry(db, "mk:s1", "crafted", "pill1").expect("mk:s1.crafted.pill1");
    assert!(!pill1.contains_key("stock"));
    let pill1_s = pill1.get("s").and_then(Value::as_f64).expect("pill1.s");
    assert!((pill1_s - 60.861_965).abs() < 1e-4, "pill1.s={pill1_s}");
    let pill1_supply_last = pill1
        .get("supply_last")
        .and_then(Value::as_f64)
        .expect("pill1.supply_last");
    assert!(
        (pill1_supply_last - 257.733_857).abs() < 1e-4,
        "pill1.supply_last={pill1_supply_last}"
    );

    let s2_art6 =
        bucket_entry(db, "mk:s2", "crafted", "artifact6").expect("mk:s2.crafted.artifact6");
    assert!(!s2_art6.contains_key("stock"));
    let s2_art6_s = s2_art6
        .get("s")
        .and_then(Value::as_f64)
        .expect("mk:s2.crafted.artifact6.s");
    assert!(
        s2_art6_s > 80.0,
        "mk:s2.crafted.artifact6 must preserve warehouse stock > 80.0, got {s2_art6_s}"
    );
    assert_eq!(
        s2_art6.get("supply_last").and_then(Value::as_f64),
        Some(0.0)
    );

    db.audit().expect("post-import audit passes");
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "Formula H gap={}",
        db.ledger_gap()
    );
}

#[test]
fn normalize_world_empty_sentinels_heals_legacy_ttd2_crafted_and_is_idempotent() {
    let mut db = WorldDb::new();
    let mut fields = OrdMap::new();
    fields.insert(
        "crafted".to_owned(),
        json!({
            "artifact2": {
                "stock": 0.0,
                "s": 102.0,
                "d": 176.0
            }
        }),
    );
    fields.insert(
        "classes".to_owned(),
        json!({
            "ore1": {
                "stock": 15.0,
                "s": 40.0,
                "d": 55.0
            }
        }),
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields,
        },
    );

    normalize_world_empty_sentinels(&mut db);

    let after_first = db
        .markets
        .get("mk:s1")
        .expect("mk:s1 exists")
        .fields
        .clone();
    let art2 = bucket_entry(&db, "mk:s1", "crafted", "artifact2").expect("mk:s1.crafted.artifact2");
    assert!(!art2.contains_key("stock"));
    assert_eq!(art2.get("s").and_then(Value::as_f64), Some(0.0));
    assert_eq!(art2.get("supply_last").and_then(Value::as_f64), Some(102.0));
    assert_eq!(art2.get("d_last").and_then(Value::as_f64), Some(176.0));
    assert_eq!(art2.get("d").and_then(Value::as_f64), Some(176.0));

    let ore1 = bucket_entry(&db, "mk:s1", "classes", "ore1").expect("mk:s1.classes.ore1");
    assert!(!ore1.contains_key("stock"));
    assert_eq!(ore1.get("s").and_then(Value::as_f64), Some(15.0));
    assert_eq!(ore1.get("supply_last").and_then(Value::as_f64), Some(40.0));
    assert_eq!(ore1.get("d_last").and_then(Value::as_f64), Some(55.0));

    // Second pass must be a strict 0-mutation no-op.
    normalize_world_empty_sentinels(&mut db);
    let after_second = &db.markets.get("mk:s1").expect("mk:s1 exists").fields;
    assert_eq!(&after_first, after_second);
}
