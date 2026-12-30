//! Unit tests for `view.rs` wire compatibility and trailing `#[serde(default)]` flags.

use serde::de::value::{Error, MapDeserializer};
use serde::de::{DeserializeSeed, IntoDeserializer, SeqAccess, Visitor};
use serde::{Deserializer, forward_to_deserialize_any};

use super::*;

fn request(pairs: Vec<(&str, &str)>) -> ViewReq {
    let de = MapDeserializer::<_, Error>::new(pairs.into_iter());
    ViewReq::deserialize(de).expect("view request")
}

#[test]
fn requests_without_the_new_fields_still_decode() {
    assert_eq!(
        request(vec![("kind", "auction_detail")]),
        ViewReq::AuctionDetail { auction_id: None }
    );
    assert_eq!(
        request(vec![("kind", "barter_detail")]),
        ViewReq::BarterDetail { partner_id: None }
    );
    assert_eq!(
        request(vec![("kind", "wiki_index")]),
        ViewReq::WikiIndex {
            query: None,
            category: None,
            offset: None,
            limit: None,
            sub_category: None,
        }
    );
    assert_eq!(
        request(vec![
            ("kind", "wiki_index"),
            ("category", "trait"),
            ("sub_category", "personality"),
        ]),
        ViewReq::WikiIndex {
            query: None,
            category: Some("trait".to_owned()),
            offset: None,
            limit: None,
            sub_category: Some("personality".to_owned()),
        }
    );
    assert_eq!(
        request(vec![("kind", "dao_way_graph"), ("way_id", "w1")]),
        ViewReq::DaoWayGraph {
            way_id: "w1".to_owned(),
            person_id: None,
        }
    );
}

#[test]
fn detail_requests_carry_their_target() {
    assert_eq!(
        request(vec![("kind", "auction_detail"), ("auction_id", "c12")]),
        ViewReq::AuctionDetail {
            auction_id: Some("c12".to_owned())
        }
    );
    assert_eq!(
        request(vec![("kind", "barter_detail"), ("partner_id", "p9")]),
        ViewReq::BarterDetail {
            partner_id: Some("p9".to_owned())
        }
    );
    assert_eq!(
        request(vec![
            ("kind", "dao_way_graph"),
            ("way_id", "w1"),
            ("person_id", "p9")
        ]),
        ViewReq::DaoWayGraph {
            way_id: "w1".to_owned(),
            person_id: Some("p9".to_owned()),
        }
    );
}

#[test]
fn world_summary_defaults_trailing_flags_and_requires_core_fields() {
    // Missing all required core fields must fail closed.
    assert!(
        WorldSummaryView::deserialize(MapDeserializer::<_, Error>::new(std::iter::empty::<(
            &str,
            &str
        )>()))
        .is_err()
    );

    // Zero-dependency 18-field legacy positional payload omitting the 3 trailing defaulted flags.
    struct PositionalEighteen(usize);
    impl<'de> Deserializer<'de> for PositionalEighteen {
        type Error = Error;
        fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
            visitor.visit_seq(self)
        }
        forward_to_deserialize_any! {
            bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
            bytes byte_buf option unit unit_struct newtype_struct seq tuple
            tuple_struct map struct enum identifier ignored_any
        }
    }
    impl<'de> SeqAccess<'de> for PositionalEighteen {
        type Error = Error;
        fn next_element_seed<T: DeserializeSeed<'de>>(
            &mut self,
            seed: T,
        ) -> Result<Option<T::Value>, Error> {
            let idx = self.0;
            self.0 += 1;
            match idx {
                0 => seed.deserialize(200_i32.into_deserializer()).map(Some),
                1 => seed.deserialize(2_u32.into_deserializer()).map(Some),
                2 => seed.deserialize(5112_u32.into_deserializer()).map(Some),
                3 => seed.deserialize(42_u32.into_deserializer()).map(Some),
                4 => seed.deserialize(5154_u32.into_deserializer()).map(Some),
                5 => seed.deserialize(100_u32.into_deserializer()).map(Some),
                6 => seed.deserialize(50_u32.into_deserializer()).map(Some),
                7 => seed.deserialize(705_u32.into_deserializer()).map(Some),
                8 => seed.deserialize(1494_u32.into_deserializer()).map(Some),
                9 => seed.deserialize(200_u32.into_deserializer()).map(Some),
                10 => seed.deserialize(300_u32.into_deserializer()).map(Some),
                11 => {
                    struct SomeStr(&'static str);
                    impl<'de> Deserializer<'de> for SomeStr {
                        type Error = Error;
                        fn deserialize_any<V: Visitor<'de>>(
                            self,
                            visitor: V,
                        ) -> Result<V::Value, Error> {
                            visitor.visit_some(self.0.into_deserializer())
                        }
                        forward_to_deserialize_any! {
                            bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
                            bytes byte_buf option unit unit_struct newtype_struct seq tuple
                            tuple_struct map struct enum identifier ignored_any
                        }
                    }
                    seed.deserialize(SomeStr("p1")).map(Some)
                }
                12 => seed.deserialize(12.5_f64.into_deserializer()).map(Some),
                13 => seed.deserialize(0.0_f64.into_deserializer()).map(Some),
                14 => seed.deserialize("42".into_deserializer()).map(Some),
                15 => seed
                    .deserialize(MapDeserializer::new(std::iter::empty::<(&str, &str)>()))
                    .map(Some),
                16 => seed.deserialize(true.into_deserializer()).map(Some),
                17 => seed.deserialize(88_u32.into_deserializer()).map(Some),
                _ => Ok(None),
            }
        }
    }

    let old = WorldSummaryView::deserialize(PositionalEighteen(0)).expect("18-field payload");
    assert_eq!(old.year, 200);
    assert_eq!(old.season, 2);
    assert_eq!(old.living_count, 5112);
    assert_eq!(old.player_id.as_deref(), Some("p1"));
    assert_eq!(old.sim_hash, U64Str::from_u64(42));
    assert!(old.data_loaded);
    assert_eq!(old.active_json_count, 88);
    assert!(!old.player_at_war && !old.in_calamity && !old.observer_mode);

    let kept = WorldSummaryView {
        year: 1,
        season: 0,
        living_count: 0,
        dead_count: 0,
        total_people: 0,
        item_count: 0,
        sect_count: 0,
        province_count: 0,
        place_count: 0,
        tie_count: 0,
        event_count: 0,
        player_id: None,
        player_balance: 0.0,
        money_ledger_gap: 0.0,
        sim_hash: U64Str::from_u64(0),
        frontend: FrontendBlock::default(),
        data_loaded: false,
        active_json_count: 0,
        player_at_war: true,
        in_calamity: true,
        observer_mode: true,
        playthrough_status: "active".to_owned(),
        biome: Some("forest".to_owned()),
        region_name: Some("Central Plains".to_owned()),
        climate_band: Some("temperate".to_owned()),
        temp_c: Some(21.5),
        retreat_wake_on_event: true,
        retreat_wake_on_season_cap: true,
        retreat_max_seasons: 20,
        retreat_wake_quest_deadline: None,
        retreat_wake_heart_demon: None,
        retreat_wake_watched_auction: None,
        retreat_wake_upkeep_shortfall: None,
        retreat_wake_open_secret_realm: None,
        retreat_wake_ripe_herb: None,
        advisor: None,
        season_time_used: None,
        can_return_to_god_view: None,
        temporary_incarnation: None,
        can_clean_reclaim: None,
        reclaim_person_id: None,
        deferred_succession_open: None,
        mission_contracts: None,
        explore_leads: None,
        last_event_duel_replay: None,
    };
    assert!(kept.player_at_war && kept.in_calamity && kept.observer_mode);
    assert!(old.playthrough_status.is_empty());
    assert!(old.biome.is_none() && old.region_name.is_none());
    assert!(old.climate_band.is_none() && old.temp_c.is_none());
    assert!(old.retreat_wake_on_event && old.retreat_wake_on_season_cap);
    assert_eq!(old.retreat_max_seasons, 20);
    assert!(old.advisor.is_none());
}

/// Minimal zero-dependency serde value used in `sim-api` unit tests to roundtrip tagged/struct DTOs.
#[derive(Debug, Clone, PartialEq)]
pub(super) enum MiniVal {
    Null,
    Bool(bool),
    Int(i64),
    Uint(u64),
    Float(f64),
    Str(String),
    Seq(Vec<MiniVal>),
    Map(Vec<(String, MiniVal)>),
}

impl MiniVal {
    pub(super) fn get(&self, key: &str) -> Option<&MiniVal> {
        let MiniVal::Map(entries) = self else {
            return None;
        };
        entries.iter().find(|(k, _)| k == key).map(|(_, v)| v)
    }

    pub(super) fn as_str(&self) -> Option<&str> {
        match self {
            MiniVal::Str(s) => Some(s.as_str()),
            _ => None,
        }
    }
}

struct MiniSer;

impl serde::Serializer for MiniSer {
    type Ok = MiniVal;
    type Error = Error;
    type SerializeSeq = MiniSeqSer;
    type SerializeTuple = MiniSeqSer;
    type SerializeTupleStruct = MiniSeqSer;
    type SerializeTupleVariant = MiniVariantSeqSer;
    type SerializeMap = MiniMapSer;
    type SerializeStruct = MiniMapSer;
    type SerializeStructVariant = MiniVariantMapSer;

    fn serialize_bool(self, v: bool) -> Result<MiniVal, Error> {
        Ok(MiniVal::Bool(v))
    }
    fn serialize_i8(self, v: i8) -> Result<MiniVal, Error> {
        Ok(MiniVal::Int(i64::from(v)))
    }
    fn serialize_i16(self, v: i16) -> Result<MiniVal, Error> {
        Ok(MiniVal::Int(i64::from(v)))
    }
    fn serialize_i32(self, v: i32) -> Result<MiniVal, Error> {
        Ok(MiniVal::Int(i64::from(v)))
    }
    fn serialize_i64(self, v: i64) -> Result<MiniVal, Error> {
        Ok(MiniVal::Int(v))
    }
    fn serialize_u8(self, v: u8) -> Result<MiniVal, Error> {
        Ok(MiniVal::Uint(u64::from(v)))
    }
    fn serialize_u16(self, v: u16) -> Result<MiniVal, Error> {
        Ok(MiniVal::Uint(u64::from(v)))
    }
    fn serialize_u32(self, v: u32) -> Result<MiniVal, Error> {
        Ok(MiniVal::Uint(u64::from(v)))
    }
    fn serialize_u64(self, v: u64) -> Result<MiniVal, Error> {
        Ok(MiniVal::Uint(v))
    }
    fn serialize_f32(self, v: f32) -> Result<MiniVal, Error> {
        Ok(MiniVal::Float(f64::from(v)))
    }
    fn serialize_f64(self, v: f64) -> Result<MiniVal, Error> {
        Ok(MiniVal::Float(v))
    }
    fn serialize_char(self, v: char) -> Result<MiniVal, Error> {
        Ok(MiniVal::Str(v.to_string()))
    }
    fn serialize_str(self, v: &str) -> Result<MiniVal, Error> {
        Ok(MiniVal::Str(v.to_owned()))
    }
    fn serialize_bytes(self, v: &[u8]) -> Result<MiniVal, Error> {
        Ok(MiniVal::Seq(
            v.iter().map(|b| MiniVal::Uint(u64::from(*b))).collect(),
        ))
    }
    fn serialize_none(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Null)
    }
    fn serialize_some<T: ?Sized + Serialize>(self, value: &T) -> Result<MiniVal, Error> {
        value.serialize(self)
    }
    fn serialize_unit(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Null)
    }
    fn serialize_unit_struct(self, _: &'static str) -> Result<MiniVal, Error> {
        Ok(MiniVal::Null)
    }
    fn serialize_unit_variant(
        self,
        _: &'static str,
        _: u32,
        var: &'static str,
    ) -> Result<MiniVal, Error> {
        Ok(MiniVal::Str(var.to_owned()))
    }
    fn serialize_newtype_struct<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        value: &T,
    ) -> Result<MiniVal, Error> {
        value.serialize(self)
    }
    fn serialize_newtype_variant<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: u32,
        var: &'static str,
        value: &T,
    ) -> Result<MiniVal, Error> {
        Ok(MiniVal::Map(vec![(var.to_owned(), value.serialize(self)?)]))
    }
    fn serialize_seq(self, len: Option<usize>) -> Result<MiniSeqSer, Error> {
        Ok(MiniSeqSer(Vec::with_capacity(len.unwrap_or(0))))
    }
    fn serialize_tuple(self, len: usize) -> Result<MiniSeqSer, Error> {
        Ok(MiniSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_tuple_struct(self, _: &'static str, len: usize) -> Result<MiniSeqSer, Error> {
        Ok(MiniSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_tuple_variant(
        self,
        _: &'static str,
        _: u32,
        var: &'static str,
        len: usize,
    ) -> Result<MiniVariantSeqSer, Error> {
        Ok(MiniVariantSeqSer(var.to_owned(), Vec::with_capacity(len)))
    }
    fn serialize_map(self, len: Option<usize>) -> Result<MiniMapSer, Error> {
        Ok(MiniMapSer {
            entries: Vec::with_capacity(len.unwrap_or(0)),
            key: None,
        })
    }
    fn serialize_struct(self, _: &'static str, len: usize) -> Result<MiniMapSer, Error> {
        Ok(MiniMapSer {
            entries: Vec::with_capacity(len),
            key: None,
        })
    }
    fn serialize_struct_variant(
        self,
        _: &'static str,
        _: u32,
        var: &'static str,
        len: usize,
    ) -> Result<MiniVariantMapSer, Error> {
        Ok(MiniVariantMapSer(var.to_owned(), Vec::with_capacity(len)))
    }
}

struct MiniSeqSer(Vec<MiniVal>);
impl serde::ser::SerializeSeq for MiniSeqSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), Error> {
        self.0.push(value.serialize(MiniSer)?);
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Seq(self.0))
    }
}
impl serde::ser::SerializeTuple for MiniSeqSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), Error> {
        self.0.push(value.serialize(MiniSer)?);
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Seq(self.0))
    }
}
impl serde::ser::SerializeTupleStruct for MiniSeqSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), Error> {
        self.0.push(value.serialize(MiniSer)?);
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Seq(self.0))
    }
}

struct MiniVariantSeqSer(String, Vec<MiniVal>);
impl serde::ser::SerializeTupleVariant for MiniVariantSeqSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), Error> {
        self.1.push(value.serialize(MiniSer)?);
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Map(vec![(self.0, MiniVal::Seq(self.1))]))
    }
}

struct MiniMapSer {
    entries: Vec<(String, MiniVal)>,
    key: Option<String>,
}
impl serde::ser::SerializeMap for MiniMapSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_key<T: ?Sized + Serialize>(&mut self, key: &T) -> Result<(), Error> {
        let MiniVal::Str(s) = key.serialize(MiniSer)? else {
            return Err(serde::ser::Error::custom("non-string map key"));
        };
        self.key = Some(s);
        Ok(())
    }
    fn serialize_value<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), Error> {
        let k = self
            .key
            .take()
            .ok_or_else(|| serde::ser::Error::custom("missing map key"))?;
        self.entries.push((k, value.serialize(MiniSer)?));
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Map(self.entries))
    }
}
impl serde::ser::SerializeStruct for MiniMapSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        key: &'static str,
        value: &T,
    ) -> Result<(), Error> {
        self.entries
            .push((key.to_owned(), value.serialize(MiniSer)?));
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Map(self.entries))
    }
}

struct MiniVariantMapSer(String, Vec<(String, MiniVal)>);
impl serde::ser::SerializeStructVariant for MiniVariantMapSer {
    type Ok = MiniVal;
    type Error = Error;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        key: &'static str,
        value: &T,
    ) -> Result<(), Error> {
        self.1.push((key.to_owned(), value.serialize(MiniSer)?));
        Ok(())
    }
    fn end(self) -> Result<MiniVal, Error> {
        Ok(MiniVal::Map(vec![(self.0, MiniVal::Map(self.1))]))
    }
}

impl<'de> Deserializer<'de> for MiniVal {
    type Error = Error;
    fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match self {
            MiniVal::Null => visitor.visit_unit(),
            MiniVal::Bool(b) => visitor.visit_bool(b),
            MiniVal::Int(i) => visitor.visit_i64(i),
            MiniVal::Uint(u) => visitor.visit_u64(u),
            MiniVal::Float(f) => visitor.visit_f64(f),
            MiniVal::Str(s) => visitor.visit_string(s),
            MiniVal::Seq(items) => {
                visitor.visit_seq(serde::de::value::SeqDeserializer::new(items.into_iter()))
            }
            MiniVal::Map(entries) => visitor.visit_map(MapDeserializer::new(entries.into_iter())),
        }
    }
    fn deserialize_option<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
        match self {
            MiniVal::Null => visitor.visit_none(),
            other => visitor.visit_some(other),
        }
    }
    fn deserialize_enum<V: Visitor<'de>>(
        self,
        _name: &'static str,
        _variants: &'static [&'static str],
        visitor: V,
    ) -> Result<V::Value, Error> {
        match self {
            MiniVal::Str(s) => visitor.visit_enum(s.into_deserializer()),
            other => other.deserialize_any(visitor),
        }
    }
    forward_to_deserialize_any! {
        bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
        bytes byte_buf unit unit_struct newtype_struct seq tuple tuple_struct
        map struct identifier ignored_any
    }
}

impl<'de> IntoDeserializer<'de, Error> for MiniVal {
    type Deserializer = Self;
    fn into_deserializer(self) -> Self::Deserializer {
        self
    }
}

pub(super) fn to_mini<T: Serialize>(value: &T) -> MiniVal {
    value.serialize(MiniSer).expect("serialize to MiniVal")
}

pub(super) fn from_mini<T: for<'de> Deserialize<'de>>(val: MiniVal) -> T {
    T::deserialize(val).expect("deserialize from MiniVal")
}

pub(super) fn export_ts_string<T: TS + 'static>() -> String {
    T::export_to_string(&ts_rs::Config::from_env()).expect("export ts")
}

#[test]
fn pending_modal_serializes_way_glimpse_and_tribulation_reward() {
    use crate::view_dao::DaoWayOfferDto;
    use crate::view_lifecycle::{PendingModalPayload, PendingModalView, TribulationRewardDto};

    let offer = DaoWayOfferDto {
        slot_index: 0,
        way_id: "am".to_owned(),
        name: "Am".to_owned(),
        category: "shadow".to_owned(),
        source: "build_affinity".to_owned(),
        summary: "Darkness path".to_owned(),
    };
    let wg_pinned = PendingModalView {
        has_pending: true,
        payload: PendingModalPayload::WayGlimpse {
            offers: vec![offer.clone()],
            way_id: Some("w1".to_owned()),
        },
        last_duel_replay: None,
    };
    let wg_val = to_mini(&wg_pinned);
    assert_eq!(
        wg_val
            .get("payload")
            .and_then(|p| p.get("kind"))
            .and_then(MiniVal::as_str),
        Some("way_glimpse")
    );
    assert_eq!(from_mini::<PendingModalView>(wg_val), wg_pinned);

    let wg_open = PendingModalView {
        has_pending: true,
        payload: PendingModalPayload::WayGlimpse {
            offers: vec![offer],
            way_id: None,
        },
        last_duel_replay: None,
    };
    assert_eq!(from_mini::<PendingModalView>(to_mini(&wg_open)), wg_open);

    let trib = PendingModalView {
        has_pending: true,
        payload: PendingModalPayload::TribulationReward {
            target_realm_index: 2,
            rewards: vec![TribulationRewardDto {
                reward_id: "r1".to_owned(),
                title: "Golden Core".to_owned(),
                summary: "+10% qi".to_owned(),
            }],
        },
        last_duel_replay: None,
    };
    let trib_val = to_mini(&trib);
    assert_eq!(
        trib_val
            .get("payload")
            .and_then(|p| p.get("kind"))
            .and_then(MiniVal::as_str),
        Some("tribulation_reward")
    );
    assert_eq!(from_mini::<PendingModalView>(trib_val), trib);

    let ts = export_ts_string::<PendingModalPayload>();
    assert!(ts.contains(r#""kind": "way_glimpse""#));
    assert!(ts.contains(r#""kind": "tribulation_reward""#));
    assert!(!ts.contains("bigint"));
}

#[test]
fn tie_row_dto_defaults_debt_strength_separately_from_debt_lt() {
    use crate::view_story::TieRowDto;

    let legacy = MiniVal::Map(vec![
        ("tie_id".to_owned(), MiniVal::Str("t1".to_owned())),
        ("target_id".to_owned(), MiniVal::Str("p2".to_owned())),
        ("target_name".to_owned(), MiniVal::Str("Han Li".to_owned())),
        ("target_realm_index".to_owned(), MiniVal::Int(1)),
        ("category".to_owned(), MiniVal::Str("sworn".to_owned())),
        ("pinned".to_owned(), MiniVal::Bool(true)),
        ("label".to_owned(), MiniVal::Str("Sworn".to_owned())),
        ("affinity".to_owned(), MiniVal::Float(60.0)),
        ("feud_score".to_owned(), MiniVal::Float(0.0)),
        ("debt_lt".to_owned(), MiniVal::Float(120.0)),
        ("alive".to_owned(), MiniVal::Bool(true)),
    ]);
    let decoded: TieRowDto = from_mini(legacy);
    assert_eq!(decoded.debt_lt, 120.0);
    assert_eq!(decoded.debt_strength, 0.0);

    let mut live = decoded;
    live.debt_lt = 0.0;
    live.debt_strength = 45.0;
    assert_eq!(from_mini::<TieRowDto>(to_mini(&live)), live);

    let ts = export_ts_string::<TieRowDto>();
    assert!(ts.contains("debt_strength: number"));
    assert!(!ts.contains("bigint"));
}

#[test]
fn talisman_item_dto_defaults_and_exports_slot_fields() {
    use crate::view_craft_abode::TalismanItemDto;

    let legacy = MiniVal::Map(vec![
        ("item_id".to_owned(), MiniVal::Str("i1".to_owned())),
        ("name".to_owned(), MiniVal::Str("Flame Charm".to_owned())),
        ("charges".to_owned(), MiniVal::Float(3.0)),
        ("max_charges".to_owned(), MiniVal::Float(3.0)),
        ("is_phu_bao".to_owned(), MiniVal::Bool(false)),
        ("active".to_owned(), MiniVal::Bool(false)),
        ("guard_rule".to_owned(), MiniVal::Null),
    ]);
    let decoded: TalismanItemDto = from_mini(legacy);
    assert!(!decoded.slotted);
    assert_eq!(decoded.slot_index, None);
    assert!(!decoded.reserved);
    assert!(!decoded.consigned);
    assert_eq!(decoded.qty, 1);

    let mut live = decoded;
    live.slotted = true;
    live.slot_index = Some(1);
    live.reserved = true;
    live.consigned = true;
    live.qty = 4;
    assert_eq!(from_mini::<TalismanItemDto>(to_mini(&live)), live);

    let ts = export_ts_string::<TalismanItemDto>();
    assert!(ts.contains("slotted: boolean"));
    assert!(ts.contains("slot_index?: number | null"));
    assert!(ts.contains("reserved: boolean"));
    assert!(ts.contains("consigned: boolean"));
    assert!(ts.contains("qty: number"));
    let trib_ts = export_ts_string::<crate::view_lifecycle::TribulationDetailView>();
    assert!(trib_ts.contains("pha_canh_count: number"));
}

#[test]
fn sect_war_dto_defaults_and_exports_is_vassal() {
    use crate::view_world::SectWarDto;

    let legacy = MiniVal::Map(vec![
        ("sect_id".to_owned(), MiniVal::Str("s2".to_owned())),
        ("sect_name".to_owned(), MiniVal::Str("Azure".to_owned())),
        ("status".to_owned(), MiniVal::Str("ally".to_owned())),
        ("relation_score".to_owned(), MiniVal::Float(50.0)),
    ]);
    let decoded: SectWarDto = from_mini(legacy);
    assert!(!decoded.is_vassal);
    assert!(decoded.sect_key.is_empty());

    let mut live = decoded;
    live.is_vassal = true;
    live.sect_key = "thanh_van".to_owned();
    assert_eq!(from_mini::<SectWarDto>(to_mini(&live)), live);

    let war_ts = export_ts_string::<SectWarDto>();
    assert!(war_ts.contains("is_vassal: boolean"));
    assert!(war_ts.contains("sect_key: string"));
    let sect_ts = export_ts_string::<crate::view_world::SectView>();
    assert!(sect_ts.contains("player_expelled: boolean"));
}

#[test]
fn item_card_abode_and_contract_sync_dtos_match_locked_wire_contract() {
    use crate::view_character::ItemCardDto;
    use crate::view_craft_abode::AbodeDetailView;

    let legacy_abode = MiniVal::Map(vec![
        ("has_abode".to_owned(), MiniVal::Bool(true)),
        ("abode_grade".to_owned(), MiniVal::Int(2)),
        ("abode_slot".to_owned(), MiniVal::Null),
        ("place_id".to_owned(), MiniVal::Str("l1".to_owned())),
        ("place_name".to_owned(), MiniVal::Str("Peak".to_owned())),
        ("qi_density".to_owned(), MiniVal::Float(1.5)),
        ("array_level".to_owned(), MiniVal::Int(1)),
        ("unpaid_seasons".to_owned(), MiniVal::Int(0)),
        ("player_balance".to_owned(), MiniVal::Float(100.0)),
        ("plots".to_owned(), MiniVal::Seq(Vec::new())),
        ("works".to_owned(), MiniVal::Seq(Vec::new())),
        ("known_herbs".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let abode: AbodeDetailView = from_mini(legacy_abode);
    assert_eq!(abode.price_mult, 1.0);
    assert!(!abode.is_rented && !abode.can_leave_abode);

    let item_ts = export_ts_string::<ItemCardDto>();
    assert!(item_ts.contains("attuned_way_id?: string | null"));
    assert!(!item_ts.contains("sealed:"));

    let legacy_item = MiniVal::Map(vec![
        ("id".to_owned(), MiniVal::Str("i9".to_owned())),
        ("name".to_owned(), MiniVal::Str("Dao Slip".to_owned())),
        ("kind".to_owned(), MiniVal::Str("dao_slip".to_owned())),
        ("template_id".to_owned(), MiniVal::Null),
        ("element".to_owned(), MiniVal::Null),
        ("grade".to_owned(), MiniVal::Int(1)),
        ("rarity".to_owned(), MiniVal::Int(2)),
        ("qty".to_owned(), MiniVal::Float(1.0)),
        ("value_lt".to_owned(), MiniVal::Float(50.0)),
        ("equipped".to_owned(), MiniVal::Bool(false)),
        ("equipped_slot".to_owned(), MiniVal::Null),
        ("bound".to_owned(), MiniVal::Bool(true)),
        ("controlled".to_owned(), MiniVal::Bool(true)),
        ("overflow".to_owned(), MiniVal::Bool(false)),
        ("set_id".to_owned(), MiniVal::Null),
        ("stat_labels".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let item: ItemCardDto = from_mini(legacy_item);
    assert_eq!(item.attuned_way_id, None);
}

#[test]
fn t086_wiki_view_and_entry_additive_wire_contract() {
    use crate::view_story::{WikiEntryDto, WikiView};

    let legacy_entry = MiniVal::Map(vec![
        ("slug".to_owned(), MiniVal::Str("trait/brave".to_owned())),
        ("category".to_owned(), MiniVal::Str("trait".to_owned())),
        ("title".to_owned(), MiniVal::Str("Brave".to_owned())),
        (
            "body_markup".to_owned(),
            MiniVal::Str("Category: Personality".to_owned()),
        ),
    ]);
    let entry: WikiEntryDto = from_mini(legacy_entry);
    assert_eq!(entry.sub_category, None);
    assert_eq!(entry.name_vi, None);
    assert_eq!(entry.links, None);

    let legacy_view = MiniVal::Map(vec![
        ("query".to_owned(), MiniVal::Null),
        ("category".to_owned(), MiniVal::Str("trait".to_owned())),
        ("total".to_owned(), MiniVal::Int(1)),
        ("entries".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let view: WikiView = from_mini(legacy_view);
    assert_eq!(view.sub_category, None);
    assert_eq!(view.offset, None);
    assert_eq!(view.limit, None);
    assert_eq!(view.category_counts, None);
    assert_eq!(view.grand_total, None);

    let entry_ts = export_ts_string::<WikiEntryDto>();
    assert!(entry_ts.contains("sub_category?: string | null"));

    let view_ts = export_ts_string::<WikiView>();
    assert!(view_ts.contains("sub_category?: string | null"));
    assert!(view_ts.contains("offset?: number | null"));
    assert!(view_ts.contains("limit?: number | null"));
    assert!(view_ts.contains("category_counts?:"));
    assert!(view_ts.contains("grand_total?: number | null"));

    let req_ts = export_ts_string::<ViewReq>();
    assert!(req_ts.contains("sub_category?: string | null"));
}
