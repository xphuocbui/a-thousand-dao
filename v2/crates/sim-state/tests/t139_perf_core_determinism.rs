//! Wave 3 `T-139` (`RC-047`, `RC-116`, `RC-118`) determinism & regression suite:
//! - `OrdMap` backed by `FxBuildHasher`, order-sensitive `PartialEq`, `eq_unordered`, and `retain()`.
//! - `WorldDb` `FxHashMap` secondary indices + dense `items_by_person` with `guarded.rs` & `audit()`.
//! - Unified zero-alloc ID `FromStr` / `IdKey::parse_str` / `IdKey::matches_str` / `parse_prefixed_id`.
//! - `import_godot_json_save` `db.next_id` key validation against `WORLD_DB_TABLES`.
//! - `sim-data` zero-`OrderedKeyTree` strict parsing & indexed `AssetSource` parity on all 88 stems.

use std::path::PathBuf;

use serde_json::json;
use sim_core::{
    ArcId, AuctionId, BeastId, ClanId, EventId, EventInstanceId, IdKey, ItemId, MAX_TABLE_ID,
    OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, SimError, TieId, WarId,
    parse_prefixed_id,
};
use sim_data::{
    AssetSource, DataVal, EventFlagRecord, FsAssetSource, GameData, ItemRecord, LoadedSourceKind,
    MemoryAssetSource, PersonRecord, PlaceRecord, StrictValue, TieRecord, discover_active_stems,
    load_logical_stem, parse_json_strict, parse_json_strict_ordered,
};
use sim_state::{EventStore, WorldDb, import_godot_json_save};

fn repo_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../..")
}

#[test]
fn ord_map_fx_hasher_order_sensitive_eq_retain_and_serde_parity() {
    let mut m1: OrdMap<String, i32> = OrdMap::with_capacity(8);
    for (k, v) in [("z", 1), ("a", 2), ("m", 3), ("b", 4), ("k", 5)] {
        m1.insert(k.to_owned(), v);
    }
    // Overwrite preserves original slot position.
    assert_eq!(m1.insert("a".to_owned(), 20), Some(2));
    assert_eq!(m1.get("a"), Some(&20));
    assert!(m1.contains_key("m"));

    let m_reordered: OrdMap<String, i32> = [("a", 20), ("z", 1), ("m", 3), ("b", 4), ("k", 5)]
        .into_iter()
        .map(|(k, v)| (k.to_owned(), v))
        .collect();
    assert_ne!(m1, m_reordered, "OrdMap PartialEq must be order-sensitive");
    assert!(m1.eq_unordered(&m_reordered));
    assert!(!m1.eq_ordered(&m_reordered));

    // retain() preserves exact relative insertion order and mutates values in place.
    m1.retain(|k, v| {
        *v += 100;
        k != "a" && k != "b"
    });
    let keys: Vec<&str> = m1.keys().map(String::as_str).collect();
    let vals: Vec<i32> = m1.values().copied().collect();
    assert_eq!(keys, vec!["z", "m", "k"]);
    assert_eq!(vals, vec![101, 103, 105]);

    // Serde JSON & MessagePack roundtrip preserve exact key insertion order.
    let json_bytes = serde_json::to_vec(&m1).expect("encode json");
    let from_json: OrdMap<String, i32> = serde_json::from_slice(&json_bytes).expect("decode json");
    assert_eq!(m1, from_json);

    let msgpack_bytes = rmp_serde::to_vec(&m1).expect("encode msgpack");
    let from_mp: OrdMap<String, i32> =
        rmp_serde::from_slice(&msgpack_bytes).expect("decode msgpack");
    assert_eq!(m1, from_mp);
}

#[test]
fn event_store_expire_flags_via_retain_preserves_insertion_order() {
    let mut store = EventStore::new();
    for (id, kind, exp) in [
        ("flag:p1|keep_first", "flag", Some(20)),
        ("flag:p1|drop_1", "flag", Some(5)),
        ("var:world|never_expire", "var", Some(0)),
        ("flag:p1|drop_2", "", Some(10)),
        ("flag:p1|keep_last", "flag", None),
    ] {
        store.set_flag(EventFlagRecord {
            id: id.to_owned(),
            kind: kind.to_owned(),
            expires_season: exp,
            ..EventFlagRecord::default()
        });
    }
    assert_eq!(store.expire_flags(10), 2);
    let remaining: Vec<&str> = store.flags.keys().map(String::as_str).collect();
    assert_eq!(
        remaining,
        vec![
            "flag:p1|keep_first",
            "var:world|never_expire",
            "flag:p1|keep_last"
        ]
    );
}

#[test]
fn world_db_dense_items_by_person_and_fx_indices_preserve_invariants() {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).expect("p1");
    let p5 = PersonId::from_u32(5).expect("p5");
    let p_sparse = PersonId::from_u32(MAX_TABLE_ID).expect("sparse pid");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let l1 = PlaceId::from_u32(1).expect("l1");
    let v1 = ProvinceId::from_u32(1).expect("v1");
    let v2 = ProvinceId::from_u32(2).expect("v2");

    db.try_upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            province_id: Some("v1".to_owned()),
            ..PlaceRecord::default()
        },
    )
    .expect("place");

    for (pid, sect, clan) in [
        (p5, Some("s1"), Some("Alpha")),
        (p1, Some("s2"), Some("alpha")),
    ] {
        db.try_upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                alive: true,
                sect_id: sect.map(str::to_owned),
                location_id: Some("l1".to_owned()),
                clan_id: clan.map(str::to_owned),
                ..PersonRecord::default()
            },
        )
        .expect("person");
    }

    let i1 = ItemId::from_u32(1).expect("i1");
    let i2 = ItemId::from_u32(2).expect("i2");
    let i3 = ItemId::from_u32(3).expect("i3");
    let i4 = ItemId::from_u32(4).expect("i4");
    let i5 = ItemId::from_u32(5).expect("i5");
    let i6 = ItemId::from_u32(6).expect("i6");

    // Insert in non-monotonic ID order to verify Table insertion-order preservation.
    for (id, owner) in [
        (i3, "p5"),
        (i1, "p1"),
        (i2, "p5"),
        (i4, "market:s1"),
        (i5, "p01"), // non-canonical leading zero stays in items_by_owner
    ] {
        db.try_upsert_item(
            id,
            ItemRecord {
                id: id.to_string(),
                owner_id: Some(owner.to_owned()),
                ..ItemRecord::default()
            },
        )
        .expect("item");
    }
    // Sparse high PersonId (> DENSE_PERSON_ITEMS_CAP) falls back to items_by_owner with zero OOM.
    db.try_upsert_item(
        i6,
        ItemRecord {
            id: i6.to_string(),
            owner_id: Some(p_sparse.to_string()),
            ..ItemRecord::default()
        },
    )
    .expect("sparse item");

    assert_eq!(db.items_by_person(p5), &[i3, i2]);
    assert_eq!(db.items_by_owner("p5"), &[i3, i2]);
    assert_eq!(db.items_by_person(p1), &[i1]);
    assert_eq!(db.items_by_owner("p1"), &[i1]);
    assert_eq!(db.items_by_owner("p01"), &[i5]);
    assert_eq!(db.items_by_owner("market:s1"), &[i4]);
    assert_eq!(db.items_by_person(p_sparse), &[i6]);
    assert_eq!(db.items_by_owner(&p_sparse.to_string()), &[i6]);
    db.audit().expect("initial audit");
    db.debug_assert_indices_synced();

    // Transfer via set_item_owner & mutate_item and remove tail owner's items (trims dense Vec).
    db.set_item_owner(i2, Some("p1".to_owned()))
        .expect("transfer i2");
    assert_eq!(db.items_by_person(p1), &[i1, i2]);
    assert_eq!(db.items_by_person(p5), &[i3]);

    db.mutate_item(i3, |it| {
        it.owner_id = Some("claim:l1:p5".to_owned());
    });
    assert!(db.items_by_person(p5).is_empty());
    assert_eq!(db.items_by_owner("claim:l1:p5"), &[i3]);
    db.audit().expect("after tail trim");
    db.debug_assert_indices_synced();

    // Guarded mutations across sect/place/province/tie keep FxHashMap buckets exact.
    db.mutate_person(p5, |p| {
        p.sect_id = Some("s2".to_owned());
    });
    assert!(db.by_sect(s1).is_empty());
    assert_eq!(db.by_sect(s2), &[p5, p1]);

    db.mutate_place(l1, |pl| {
        pl.province_id = Some("v2".to_owned());
    });
    assert!(db.by_province(v1).is_empty());
    assert_eq!(db.by_province(v2), &[p5, p1]);

    let t1 = TieId::from_u32(1).expect("t1");
    db.try_upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p5".to_owned(),
            b: "p1".to_owned(),
            ..TieRecord::default()
        },
    )
    .expect("tie");
    assert_eq!(db.tie_by_pair(p1, p5), Some(t1));
    db.audit().expect("final audit");
    db.debug_assert_indices_synced();

    // MessagePack roundtrip rebuilds dense items_by_person and FxHashMap indices identically.
    let encoded = rmp_serde::to_vec(&db).expect("encode db");
    let decoded: WorldDb = rmp_serde::from_slice(&encoded).expect("decode db");
    assert_eq!(decoded.items_by_person(p1), &[i1, i2]);
    assert_eq!(decoded.items_by_person(p_sparse), &[i6]);
    assert_eq!(decoded.items_by_owner("claim:l1:p5"), &[i3]);
    assert_eq!(decoded.by_sect(s2), &[p5, p1]);
    assert_eq!(decoded.by_province(v2), &[p5, p1]);
    decoded.audit().expect("roundtrip audit");
}

#[test]
fn zero_alloc_unified_id_parsing_and_legacy_prefixes() {
    fn assert_canonical<Id: IdKey + std::str::FromStr>(raw: &str, expected_u32: u32)
    where
        Id::Err: std::fmt::Debug,
    {
        let parsed: Id = raw.parse().expect("FromStr");
        assert_eq!(parsed.get(), expected_u32);
        assert_eq!(Id::parse_str(raw), Some(parsed));
        assert_eq!(parse_prefixed_id::<Id>(Id::PREFIX, raw), Some(parsed));
        let canon = parsed.to_string();
        assert!(parsed.matches_str(&canon));
        assert!(!parsed.matches_str(&format!("{}0{expected_u32}", Id::PREFIX)));
    }

    fn assert_legacy<Id: IdKey + std::str::FromStr>(
        legacy_prefix: &str,
        raw: &str,
        expected_u32: u32,
    ) where
        Id::Err: std::fmt::Debug,
    {
        let parsed: Id = raw.parse().expect("legacy FromStr");
        assert_eq!(parsed.get(), expected_u32);
        assert_eq!(Id::parse_str(raw), Some(parsed));
        assert_eq!(
            parse_prefixed_id::<Id>(Id::PREFIX, raw),
            None,
            "parse_prefixed_id must enforce strict explicit prefix '{prefix}' for '{raw}'",
            prefix = Id::PREFIX
        );
        assert_eq!(parse_prefixed_id::<Id>(legacy_prefix, raw), Some(parsed));
        assert!(!parsed.matches_str(raw));
    }

    assert_canonical::<PersonId>("p42", 42);
    assert_canonical::<SectId>("s7", 7);
    assert_canonical::<ProvinceId>("v705", 705);
    assert_legacy::<ProvinceId>("prov", "prov705", 705);
    assert_canonical::<RegionId>("r20", 20);
    assert_canonical::<PlaceId>("l220", 220);
    assert_legacy::<PlaceId>("pl", "pl220", 220);
    assert_canonical::<ClanId>("cl9", 9);
    assert_canonical::<BeastId>("bs12", 12);
    assert_canonical::<ItemId>("i999", 999);
    assert_canonical::<EventId>("e100", 100);
    assert_canonical::<EventInstanceId>("ei8", 8);
    assert_canonical::<ArcId>("arc3", 3);
    assert_canonical::<TieId>("t55", 55);
    assert_canonical::<AuctionId>("c14", 14);
    assert_canonical::<WarId>("war2", 2);

    // Custom explicit prefix still supported (e.g. legacy auction ref "a7").
    assert_eq!(
        parse_prefixed_id::<AuctionId>("a", "a7").map(IdKey::get),
        Some(7)
    );
    assert!("a7".parse::<AuctionId>().is_err());

    // Canonical matches_str rejects legacy alias strings (matches Display form only).
    let l220 = PlaceId::from_u32(220).expect("l220");
    assert!(l220.matches_str("l220"));
    assert!(!l220.matches_str("pl220"));

    // Invalid inputs including non-ASCII UTF-8 bytes rejected uniformly.
    let p1 = PersonId::from_u32(1).expect("p1");
    for bad in [
        "",
        "p",
        "p0",
        "p01",
        "p+1",
        "p-1",
        "p4294967296",
        "p99999999999",
        "p1a",
        "s1",
        "p١",
        "p1é",
        "p1\u{00A0}",
    ] {
        assert!(bad.parse::<PersonId>().is_err(), "{bad} must fail FromStr");
        assert!(
            PersonId::parse_str(bad).is_none(),
            "{bad} must fail parse_str"
        );
        assert!(
            parse_prefixed_id::<PersonId>("p", bad).is_none(),
            "{bad} must fail parse_prefixed_id"
        );
        assert!(!p1.matches_str(bad), "{bad} must fail matches_str");
    }
    for (bad_place, bad_prov) in [("l１", "v12\u{00A0}"), ("l1é", "v١")] {
        assert!(bad_place.parse::<PlaceId>().is_err());
        assert!(PlaceId::parse_str(bad_place).is_none());
        assert!(parse_prefixed_id::<PlaceId>("l", bad_place).is_none());
        assert!(!l220.matches_str(bad_place));
        assert!(bad_prov.parse::<ProvinceId>().is_err());
        assert!(ProvinceId::parse_str(bad_prov).is_none());
        assert!(parse_prefixed_id::<ProvinceId>("v", bad_prov).is_none());
    }

    // Serde zero-alloc Visitor roundtrip.
    let pid: PersonId = serde_json::from_str("\"p123\"").expect("serde person");
    assert_eq!(pid.get(), 123);
    let legacy_pl: PlaceId = serde_json::from_str("\"pl45\"").expect("serde legacy place");
    assert_eq!(legacy_pl.get(), 45);
}

#[test]
fn import_godot_json_rejects_legacy_place_and_province_table_keys_and_collisions() {
    let wrap = |tables_raw: &str| {
        format!(
            r#"{{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{{"tables":{{{tables_raw}}},"next_id":{{}}}}}}"#
        )
    };

    // 1. Legacy "pl220" table key rejected with InvalidId("l", "pl220").
    let err_pl = import_godot_json_save(
        wrap(r#""places":{"pl220":{"id":"pl220","name":"Legacy"}}"#).as_bytes(),
    )
    .expect_err("legacy place key 'pl220' must be rejected");
    assert!(
        matches!(err_pl, SimError::InvalidId { expected_prefix: "l", ref raw } if raw == "pl220"),
        "expected InvalidId(l, pl220), got {err_pl:?}"
    );

    // 2. Legacy "prov12" table key rejected with InvalidId("v", "prov12").
    let err_prov = import_godot_json_save(
        wrap(r#""provinces":{"prov12":{"id":"prov12","name":"Legacy"}}"#).as_bytes(),
    )
    .expect_err("legacy province key 'prov12' must be rejected");
    assert!(
        matches!(err_prov, SimError::InvalidId { expected_prefix: "v", ref raw } if raw == "prov12"),
        "expected InvalidId(v, prov12), got {err_prov:?}"
    );

    // 3. Place alias collisions in both key orders rejected instead of silently overwriting PlaceId(220).
    for tables_raw in [
        r#""places":{"l220":{"id":"l220","name":"Canon"},"pl220":{"id":"pl220","name":"Shadow"}}"#,
        r#""places":{"pl220":{"id":"pl220","name":"Shadow"},"l220":{"id":"l220","name":"Canon"}}"#,
    ] {
        let err = import_godot_json_save(wrap(tables_raw).as_bytes())
            .expect_err("place alias collision must be rejected");
        assert!(
            matches!(err, SimError::InvalidId { expected_prefix: "l", ref raw } if raw == "pl220"),
            "expected InvalidId(l, pl220), got {err:?}"
        );
    }

    // 4. Province alias collisions in both key orders rejected instead of silently overwriting ProvinceId(12).
    for tables_raw in [
        r#""provinces":{"v12":{"id":"v12","name":"Canon"},"prov12":{"id":"prov12","name":"Shadow"}}"#,
        r#""provinces":{"prov12":{"id":"prov12","name":"Shadow"},"v12":{"id":"v12","name":"Canon"}}"#,
    ] {
        let err = import_godot_json_save(wrap(tables_raw).as_bytes())
            .expect_err("province alias collision must be rejected");
        assert!(
            matches!(err, SimError::InvalidId { expected_prefix: "v", ref raw } if raw == "prov12"),
            "expected InvalidId(v, prov12), got {err:?}"
        );
    }

    // 5. Positive control: canonical "l220" and "v12" import, roundtrip through WorldDb, and audit clean.
    let imported = import_godot_json_save(
        wrap(r#""places":{"l220":{"id":"l220"}},"provinces":{"v12":{"id":"v12"}}"#).as_bytes(),
    )
    .expect("canonical place & province must import");
    let mp = rmp_serde::to_vec(&imported.db).expect("encode db");
    let decoded: WorldDb = rmp_serde::from_slice(&mp).expect("decode db");
    decoded.audit().expect("decoded audit");
    assert!(
        decoded
            .places
            .get(PlaceId::from_u32(220).expect("l220"))
            .is_some()
    );
    assert!(
        decoded
            .provinces
            .get(ProvinceId::from_u32(12).expect("v12"))
            .is_some()
    );

    // 6. Strict-vs-legacy parser contract across parse_prefixed_id, parse_str, FromStr, Deserialize.
    let l220 = PlaceId::from_u32(220).expect("l220");
    let v12 = ProvinceId::from_u32(12).expect("v12");
    assert_eq!(parse_prefixed_id::<PlaceId>("l", "pl220"), None);
    assert_eq!(parse_prefixed_id::<ProvinceId>("v", "prov12"), None);
    assert_eq!(parse_prefixed_id::<PlaceId>("pl", "pl220"), Some(l220));
    assert_eq!(parse_prefixed_id::<ProvinceId>("prov", "prov12"), Some(v12));
    assert_eq!(PlaceId::parse_str("pl220"), Some(l220));
    assert_eq!("pl220".parse::<PlaceId>().ok(), Some(l220));
    assert_eq!(
        serde_json::from_str::<PlaceId>("\"pl220\"").ok(),
        Some(l220)
    );
    assert_eq!(ProvinceId::parse_str("prov12"), Some(v12));
    assert_eq!("prov12".parse::<ProvinceId>().ok(), Some(v12));
    assert_eq!(
        serde_json::from_str::<ProvinceId>("\"prov12\"").ok(),
        Some(v12)
    );

    // 7. WorldDb::set_person_location canonicalizes raw legacy location_id "pl220" -> "l220".
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).expect("p1");
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            location_id: Some("pl220".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.set_person_location(p1, Some(l220))
        .expect("canonicalize location_id");
    assert_eq!(
        db.people.get(p1).expect("p1").location_id.as_deref(),
        Some("l220")
    );
    assert_eq!(db.by_place(l220), &[p1]);
    db.audit().expect("canonicalized location audit");
}

#[test]
fn dense_person_items_cap_boundary_and_tail_trim() {
    let mut db = WorldDb::new();
    let p_below = PersonId::from_u32(262_143).expect("cap-1");
    let p_at = PersonId::from_u32(262_144).expect("cap");
    let p_above = PersonId::from_u32(262_145).expect("cap+1");
    let i1 = ItemId::from_u32(1).expect("i1");
    let i2 = ItemId::from_u32(2).expect("i2");
    let i3 = ItemId::from_u32(3).expect("i3");

    for (iid, owner) in [
        (i1, p_below.to_string()),
        (i2, p_at.to_string()),
        (i3, p_above.to_string()),
    ] {
        db.try_upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(owner),
                ..ItemRecord::default()
            },
        )
        .expect("upsert boundary item");
    }
    for (pid, expected) in [
        (p_below, &[i1][..]),
        (p_at, &[i2][..]),
        (p_above, &[i3][..]),
    ] {
        assert_eq!(db.items_by_person(pid), expected);
        assert_eq!(db.items_by_owner(&pid.to_string()), expected);
    }
    db.audit().expect("boundary audit");
    db.debug_assert_indices_synced();

    // Detach item at exact dense ceiling (262_144) to exercise tail-pop trim.
    db.set_item_owner(i2, None).expect("detach at cap");
    assert!(db.items_by_person(p_at).is_empty());
    assert!(db.items_by_owner("p262144").is_empty());
    assert_eq!(db.items_by_person(p_below), &[i1]);
    assert_eq!(db.items_by_person(p_above), &[i3]);
    db.audit().expect("post-trim boundary audit");
    db.debug_assert_indices_synced();
}

#[test]
fn strict_value_parse_json_strict_edges_sharded_parity_and_fs_clear_cache() {
    // StrictValue Deserialize: valid + duplicate-key rejection.
    let ok_sv: StrictValue = serde_json::from_str(r#"{"a":1,"b":[true,null]}"#).expect("valid sv");
    assert_eq!(ok_sv.0["a"], 1);
    assert!(serde_json::from_str::<StrictValue>(r#"{"a":1,"a":2}"#).is_err());

    // parse_json_strict trailing data & float overflow rejection.
    assert!(parse_json_strict(br#"{"a":1} trailing"#, "trailing").is_err());
    assert!(parse_json_strict(br#"{}{}"#, "two_roots").is_err());
    assert!(parse_json_strict(br#"{"x":1e999}"#, "overflow").is_err());

    // Synthetic sharded stem loaded via load_logical_stem (need_order = false) matches monolith
    // Value parity and rejects duplicate keys inside shards.
    let mut mem = MemoryAssetSource::new();
    mem.insert(
        "pack/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"pack","merge":{"rows":{"strategy":"concat_list","unique_key":"id"},"dict":"merge_dict"},"shards":["a.json","b.json"]}"#.to_vec(),
    );
    mem.insert("pack/_meta.json", br#"{"schema_version":1}"#.to_vec());
    mem.insert(
        "pack/a.json",
        br#"{"rows":[{"id":"r1","v":1}],"dict":{"k1":"v1"}}"#.to_vec(),
    );
    mem.insert(
        "pack/b.json",
        br#"{"rows":[{"id":"r2","v":2}],"dict":{"k2":"v2"}}"#.to_vec(),
    );
    let (sharded_val, kind, _) = load_logical_stem(&mem, "pack").expect("load sharded pack");
    assert_eq!(kind, LoadedSourceKind::Sharded);
    let expected = json!({
        "schema_version": 1,
        "rows": [{"id": "r1", "v": 1}, {"id": "r2", "v": 2}],
        "dict": {"k1": "v1", "k2": "v2"}
    });
    assert_eq!(sharded_val, expected);

    // Duplicate key inside a shard must still be rejected in unordered mode.
    mem.insert(
        "pack/b.json",
        br#"{"rows":[{"id":"r2","v":2}],"dict":{"k2":1,"k2":2}}"#.to_vec(),
    );
    assert!(load_logical_stem(&mem, "pack").is_err());

    // FsAssetSource::clear_cache allows repeated reads cleanly.
    let data_dir = repo_root().join("assets/data");
    let fs_src = FsAssetSource::new(&data_dir, None);
    let b1 = fs_src.read_bytes("provinces.json").expect("read #1");
    fs_src.clear_cache();
    let b2 = fs_src.read_bytes("provinces.json").expect("read #2");
    assert_eq!(b1, b2);
}

#[test]
fn import_json_rejects_unknown_next_id_keys() {
    let payload = json!({
        "version": 3,
        "seed": "1",
        "rng_state": "1",
        "rng_seed": "1",
        "year": 1,
        "season": 0,
        "player_id": "",
        "db": {
            "tables": {},
            "next_id": {
                "people": 5,
                "bogus_table": 9
            }
        }
    });
    let err = import_godot_json_save(payload.to_string().as_bytes())
        .expect_err("unknown db.next_id key must be rejected");
    assert!(
        err.to_string().contains("db.next_id.bogus_table"),
        "unexpected error: {err}"
    );
}

#[test]
fn sim_data_order_insensitive_bypass_and_indexed_asset_sources_are_byte_identical() {
    let data_dir = repo_root().join("assets/data");
    let fs_src = FsAssetSource::new(&data_dir, None);
    let stems = discover_active_stems(&fs_src).expect("discover 88 stems");
    assert_eq!(stems.len(), 88);

    // Build an indexed MemoryAssetSource mirror and verify every stem parses identically
    // with and without OrderedKeyTree.
    let mut mem_src = MemoryAssetSource::new();
    for stem in &stems {
        let (val_fast, kind_fast, len_fast) = load_logical_stem(&fs_src, stem).expect("fast load");
        assert_eq!(kind_fast, LoadedSourceKind::Monolith);
        let raw_path = format!("{stem}.json");
        let bytes = fs_src.read_bytes(&raw_path).expect("read raw");
        assert_eq!(bytes.len() as u64, len_fast);

        let val_strict = parse_json_strict(&bytes, &raw_path).expect("strict no-tree");
        let (val_ord, _tree) =
            parse_json_strict_ordered(&bytes, &raw_path).expect("strict ordered");
        assert_eq!(val_fast, val_strict, "stem {stem} fast vs strict mismatch");
        assert_eq!(
            val_strict, val_ord,
            "stem {stem} strict vs ordered mismatch"
        );

        mem_src.insert(raw_path, bytes);
    }

    // Load l10n files into mem_src so full GameData::load matches FsAssetSource.
    for loc in ["en", "vi", "zh_CN"] {
        let dir = format!("l10n/{loc}");
        for fname in fs_src.list_json_files(&dir).expect("list l10n") {
            let rel = format!("{dir}/{fname}");
            let bytes = fs_src.read_bytes(&rel).expect("read l10n");
            mem_src.insert(rel, bytes);
        }
    }

    let gd_fs = GameData::load(&fs_src).expect("GameData from FsAssetSource");
    let gd_mem = GameData::load(&mem_src).expect("GameData from MemoryAssetSource");
    assert_eq!(gd_fs.active_file_count(), 88);
    assert_eq!(gd_mem.active_file_count(), 88);
    assert_eq!(gd_fs.w_meta, gd_mem.w_meta);
    assert_eq!(gd_fs.dao_do_map.nodes.len(), gd_mem.dao_do_map.nodes.len());
    assert_eq!(gd_fs.dao_total_nodes(), gd_mem.dao_total_nodes());
    assert_eq!(gd_fs.combat_effects.len(), gd_mem.combat_effects.len());
    assert_eq!(
        gd_fs.npc_dialogue_lines.tone_by_trait,
        gd_mem.npc_dialogue_lines.tone_by_trait
    );

    // Verify DataVal::get works with borrowed &str without allocating.
    let mut dv_map = OrdMap::new();
    dv_map.insert("alpha".to_owned(), DataVal::Int(42));
    let dv = DataVal::Map(Box::new(dv_map));
    assert_eq!(dv.get("alpha"), Some(&DataVal::Int(42)));
    assert_eq!(dv.get("missing"), None);

    // Verify MemoryAssetSource lowercase index still detects same-layer case collisions.
    let mut colliding = MemoryAssetSource::new();
    colliding.insert("Foo.json", b"{}".to_vec());
    colliding.insert("foo.json", b"{}".to_vec());
    assert!(colliding.read_bytes("foo.json").is_err());
    assert!(colliding.try_exists("FOO.json").is_err());
}

#[test]
fn y200_prestate_dense_items_by_person_and_roundtrip_parity() {
    let fixture = repo_root().join("v2/tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let bytes = std::fs::read(&fixture).expect("read y200_prestate.json");
    let imported = import_godot_json_save(&bytes).expect("import y200_prestate.json");

    imported.db.audit().expect("y200 audit");
    imported.db.debug_assert_indices_synced();

    let mut checked_people = 0usize;
    let mut total_person_items = 0usize;
    for (pid, _) in imported.db.people.iter() {
        let by_dense = imported.db.items_by_person(pid);
        let by_str = imported.db.items_by_owner(&pid.to_string());
        assert_eq!(by_dense, by_str, "mismatch for {pid}");
        total_person_items += by_dense.len();
        checked_people += 1;
    }
    assert_eq!(checked_people, 5_350);
    assert!(total_person_items > 1_000, "expected owned items in y200");

    // Deterministic MessagePack encode -> decode -> re-encode must be byte-identical.
    let mp1 = rmp_serde::to_vec(&imported.db).expect("encode y200 #1");
    let rt: WorldDb = rmp_serde::from_slice(&mp1).expect("decode y200");
    rt.audit().expect("roundtrip y200 audit");
    let mp2 = rmp_serde::to_vec(&rt).expect("encode y200 #2");
    assert_eq!(
        mp1, mp2,
        "WorldDb MessagePack roundtrip must be byte-identical"
    );
}
