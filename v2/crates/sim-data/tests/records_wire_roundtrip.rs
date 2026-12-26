//! Positional `rmp_serde`-equivalent wire roundtrip tests for all persisted records
//! (`RC601-P1-01`, `RC601-P2-13`).
//!
//! Serializes structs as positional arrays (mirroring `rmp_serde::encode::to_vec`, where any
//! field with `skip_serializing_if` that evaluates to `true` is omitted and shifts subsequent
//! slots left) and decodes structs strictly by array index (`visit_seq`).

use std::fmt;

use serde::de::{self, Deserialize, DeserializeSeed, Deserializer, SeqAccess, Visitor};
use serde::ser::{self, Serialize, Serializer};
use serde_json::{Map, Value, json};
use sim_core::OrdMap;
use sim_data::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventRecord, EventStoryRecord,
    GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, QuestBoardRecord,
    RatingRecord, RegionRecord, SectRecord, StandingRecord, TieRecord,
};

#[derive(Debug)]
struct WireErr(String);

impl fmt::Display for WireErr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for WireErr {}

impl ser::Error for WireErr {
    fn custom<T: fmt::Display>(msg: T) -> Self {
        Self(msg.to_string())
    }
}

impl de::Error for WireErr {
    fn custom<T: fmt::Display>(msg: T) -> Self {
        Self(msg.to_string())
    }
}

/// Positional serializer matching `rmp_serde::encode::to_vec` struct encoding.
struct PosSer;

impl Serializer for PosSer {
    type Ok = Value;
    type Error = WireErr;
    type SerializeSeq = PosSeqSer;
    type SerializeTuple = PosSeqSer;
    type SerializeTupleStruct = PosSeqSer;
    type SerializeTupleVariant = PosSeqSer;
    type SerializeMap = PosMapSer;
    type SerializeStruct = PosSeqSer;
    type SerializeStructVariant = PosSeqSer;

    fn serialize_bool(self, v: bool) -> Result<Value, WireErr> {
        Ok(Value::Bool(v))
    }
    fn serialize_i8(self, v: i8) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_i16(self, v: i16) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_i32(self, v: i32) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_i64(self, v: i64) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_u8(self, v: u8) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_u16(self, v: u16) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_u32(self, v: u32) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_u64(self, v: u64) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_f32(self, v: f32) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_f64(self, v: f64) -> Result<Value, WireErr> {
        Ok(json!(v))
    }
    fn serialize_char(self, v: char) -> Result<Value, WireErr> {
        Ok(Value::String(v.to_string()))
    }
    fn serialize_str(self, v: &str) -> Result<Value, WireErr> {
        Ok(Value::String(v.to_owned()))
    }
    fn serialize_bytes(self, v: &[u8]) -> Result<Value, WireErr> {
        Ok(Value::Array(v.iter().map(|b| json!(b)).collect()))
    }
    fn serialize_none(self) -> Result<Value, WireErr> {
        Ok(Value::Null)
    }
    fn serialize_some<T: ?Sized + Serialize>(self, value: &T) -> Result<Value, WireErr> {
        value.serialize(self)
    }
    fn serialize_unit(self) -> Result<Value, WireErr> {
        Ok(Value::Null)
    }
    fn serialize_unit_struct(self, _: &'static str) -> Result<Value, WireErr> {
        Ok(Value::Null)
    }
    fn serialize_unit_variant(
        self,
        _: &'static str,
        _: u32,
        v: &'static str,
    ) -> Result<Value, WireErr> {
        Ok(Value::String(v.to_owned()))
    }
    fn serialize_newtype_struct<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        value: &T,
    ) -> Result<Value, WireErr> {
        value.serialize(self)
    }
    fn serialize_newtype_variant<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        value: &T,
    ) -> Result<Value, WireErr> {
        value.serialize(self)
    }
    fn serialize_seq(self, len: Option<usize>) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len.unwrap_or(0))))
    }
    fn serialize_tuple(self, len: usize) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_tuple_struct(self, _: &'static str, len: usize) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_tuple_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        len: usize,
    ) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_map(self, len: Option<usize>) -> Result<PosMapSer, WireErr> {
        Ok(PosMapSer {
            map: Map::with_capacity(len.unwrap_or(0)),
            key: None,
        })
    }
    fn serialize_struct(self, _: &'static str, len: usize) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len)))
    }
    fn serialize_struct_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        len: usize,
    ) -> Result<PosSeqSer, WireErr> {
        Ok(PosSeqSer(Vec::with_capacity(len)))
    }
    fn is_human_readable(&self) -> bool {
        false
    }
}

struct PosSeqSer(Vec<Value>);

impl ser::SerializeSeq for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

impl ser::SerializeTuple for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

impl ser::SerializeTupleStruct for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

impl ser::SerializeTupleVariant for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

impl ser::SerializeStruct for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        _: &'static str,
        value: &T,
    ) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

impl ser::SerializeStructVariant for PosSeqSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        _: &'static str,
        value: &T,
    ) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Array(self.0))
    }
}

struct PosMapSer {
    map: Map<String, Value>,
    key: Option<String>,
}

impl ser::SerializeMap for PosMapSer {
    type Ok = Value;
    type Error = WireErr;
    fn serialize_key<T: ?Sized + Serialize>(&mut self, key: &T) -> Result<(), WireErr> {
        let Value::String(k) = key.serialize(PosSer)? else {
            return Err(WireErr("non-string map key".to_owned()));
        };
        self.key = Some(k);
        Ok(())
    }
    fn serialize_value<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        let k = self
            .key
            .take()
            .ok_or_else(|| WireErr("missing map key".to_owned()))?;
        self.map.insert(k, value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<Value, WireErr> {
        Ok(Value::Object(self.map))
    }
}

/// Positional deserializer matching `rmp_serde::decode::from_slice` struct decoding.
struct PosDe(Value);

impl<'de> Deserializer<'de> for PosDe {
    type Error = WireErr;

    fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            Value::Null => visitor.visit_unit(),
            Value::Bool(b) => visitor.visit_bool(b),
            Value::Number(n) => {
                if let Some(i) = n.as_i64() {
                    visitor.visit_i64(i)
                } else if let Some(u) = n.as_u64() {
                    visitor.visit_u64(u)
                } else {
                    visitor.visit_f64(n.as_f64().unwrap_or(0.0))
                }
            }
            Value::String(s) => visitor.visit_string(s),
            Value::Array(arr) => visitor.visit_seq(PosSeqDe(arr.into_iter())),
            Value::Object(map) => visitor.visit_map(PosMapDe {
                iter: map.into_iter(),
                val: None,
            }),
        }
    }

    fn deserialize_option<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            Value::Null => visitor.visit_none(),
            other => visitor.visit_some(PosDe(other)),
        }
    }

    fn deserialize_bytes<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            Value::Array(arr) => {
                let mut bytes = Vec::with_capacity(arr.len());
                for v in arr {
                    let b = v
                        .as_u64()
                        .and_then(|u| u8::try_from(u).ok())
                        .ok_or_else(|| WireErr("invalid byte in bytes array".to_owned()))?;
                    bytes.push(b);
                }
                visitor.visit_byte_buf(bytes)
            }
            other => PosDe(other).deserialize_any(visitor),
        }
    }

    fn deserialize_byte_buf<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        self.deserialize_bytes(visitor)
    }

    fn is_human_readable(&self) -> bool {
        false
    }

    serde::forward_to_deserialize_any! {
        bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
        unit unit_struct newtype_struct seq tuple tuple_struct map struct enum
        identifier ignored_any
    }
}

struct PosSeqDe(std::vec::IntoIter<Value>);

impl<'de> SeqAccess<'de> for PosSeqDe {
    type Error = WireErr;
    fn next_element_seed<T: DeserializeSeed<'de>>(
        &mut self,
        seed: T,
    ) -> Result<Option<T::Value>, WireErr> {
        match self.0.next() {
            Some(v) => seed.deserialize(PosDe(v)).map(Some),
            None => Ok(None),
        }
    }
}

struct PosMapDe {
    iter: serde_json::map::IntoIter,
    val: Option<Value>,
}

impl<'de> de::MapAccess<'de> for PosMapDe {
    type Error = WireErr;
    fn next_key_seed<K: DeserializeSeed<'de>>(
        &mut self,
        seed: K,
    ) -> Result<Option<K::Value>, WireErr> {
        match self.iter.next() {
            Some((k, v)) => {
                self.val = Some(v);
                seed.deserialize(PosDe(Value::String(k))).map(Some)
            }
            None => Ok(None),
        }
    }
    fn next_value_seed<V: DeserializeSeed<'de>>(&mut self, seed: V) -> Result<V::Value, WireErr> {
        let v = self
            .val
            .take()
            .ok_or_else(|| WireErr("missing map value".to_owned()))?;
        seed.deserialize(PosDe(v))
    }
}

fn positional_encode<T: Serialize>(value: &T) -> Result<Value, WireErr> {
    value.serialize(PosSer)
}

fn positional_decode<T: for<'de> Deserialize<'de>>(wire: Value) -> Result<T, WireErr> {
    T::deserialize(PosDe(wire))
}

fn sample_extras() -> OrdMap<String, Value> {
    let mut extras = OrdMap::new();
    extras.insert("k".to_owned(), json!(1));
    extras
}

#[test]
fn person_record_positional_rmp_roundtrip_and_legacy_168_slot_extras() {
    let mut person = PersonRecord {
        id: "p42".to_owned(),
        name: "Han Li".to_owned(),
        alive: true,
        tree_nodes: vec![1, 42, 999],
        gp_access_toggles: None,
        bonus_mastery_points: None,
        avatar_way_id: Some("ky_go".to_owned()),
        prep_choice_presets: None,
        stored_jade_art: None,
        si_chosen_tag: None,
        former_sect_id: None,
        milestone_founded_clan: Some(true),
        signature_forged_item_name: None,
        extras: sample_extras(),
        ..PersonRecord::default()
    };

    let wire = positional_encode(&person).expect("positional encode");
    let slots = wire.as_array().expect("positional PersonRecord array");
    assert_eq!(slots.len(), 177, "PersonRecord must emit all 177 slots");
    assert_eq!(slots[167], json!({"k": 1}), "slot 167 must be extras");
    assert_eq!(slots[168], Value::Null, "slot 168 is gp_access_toggles");
    assert_eq!(slots[169], Value::Null, "slot 169 is bonus_mastery_points");
    assert_eq!(slots[170], json!("ky_go"), "slot 170 is avatar_way_id");
    assert_eq!(
        slots[175],
        json!(true),
        "slot 175 is milestone_founded_clan"
    );

    let decoded: PersonRecord = positional_decode(wire).expect("positional decode");
    assert_eq!(decoded, person);

    // Legacy 168-slot Tag-2 save: slot 167 holds `extras`, slots 168..=176 omitted.
    person.extras = OrdMap::new();
    let full_slots = positional_encode(&person)
        .expect("encode legacy base")
        .as_array()
        .expect("array")
        .clone();
    let mut legacy_168 = full_slots[..168].to_vec();
    legacy_168[167] = json!({"legacy": 7});

    let legacy_decoded: PersonRecord =
        positional_decode(Value::Array(legacy_168)).expect("decode legacy 168");
    assert_eq!(legacy_decoded.extras.get("legacy"), Some(&json!(7)));
    assert_eq!(legacy_decoded.gp_access_toggles, None);
    assert_eq!(legacy_decoded.bonus_mastery_points, None);
    assert_eq!(legacy_decoded.avatar_way_id, None);
    assert_eq!(legacy_decoded.milestone_founded_clan, None);
}

#[test]
fn all_persisted_records_positional_roundtrip_with_empty_and_nonempty_extras() {
    macro_rules! check_record {
        ($ty:ty) => {{
            let empty = <$ty>::default();
            let encoded_empty = positional_encode(&empty).expect("encode empty");
            let decoded_empty: $ty = positional_decode(encoded_empty).expect("decode empty");
            assert_eq!(decoded_empty, empty, "empty {}", stringify!($ty));

            let mut with_extras = <$ty>::default();
            with_extras.extras = sample_extras();
            let encoded_extras = positional_encode(&with_extras).expect("encode extras");
            let decoded_extras: $ty = positional_decode(encoded_extras).expect("decode extras");
            assert_eq!(decoded_extras, with_extras, "extras {}", stringify!($ty));
        }};
    }

    check_record!(ItemRecord);
    check_record!(SectRecord);
    check_record!(PlaceRecord);
    check_record!(ProvinceRecord);
    check_record!(RegionRecord);
    check_record!(TieRecord);
    check_record!(EventRecord);
    check_record!(AuctionRecord);
    check_record!(RatingRecord);
    check_record!(StandingRecord);
    check_record!(GreatProjectRecord);
    check_record!(EventFlagRecord);
    check_record!(EventFollowupRecord);
    check_record!(EventStoryRecord);
    check_record!(QuestBoardRecord);
}
