//! `T-123` (`RC-115`): CI positional `rmp_serde` arity guard covering:
//! 1. All 17 persisted record structs in `sim-data/src/records*.rs` using `skip_serializing_if`,
//!    verifying empty & populated positional arity (`populated == empty + 1`), proving the
//!    conditionally-skipped field is strictly the final slot (cannot shift any later field left),
//!    and asserting exact positional round-trip equality.
//! 2. Source audit verifying total `skip_serializing_if` count across `records*.rs` remains `17`.
//! 3. Exact slot-by-slot `PersonRecord` schema lock across all `177` slots (`0..=176`) matching
//!    `save_sparse_people.rs` and legacy 168-slot Tag-2 saves.

use std::fmt;
use std::path::PathBuf;

use serde::de::{self, Deserialize, DeserializeSeed, Deserializer, SeqAccess, Visitor};
use serde::ser::{self, Serialize, Serializer};
use serde_json::{json, Value};
use sim_core::OrdMap;
use sim_data::{
    AssetSource, AuctionRecord, BtFateRecord, EventFlagRecord, EventFollowupRecord, EventRecord,
    EventStoryRecord, FsAssetSource, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, RatingRecord, RegionRecord, SectRecord, StandingRecord,
    TieRecord, WorldNamedRecords,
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

/// Order-preserving positional wire value (mirrors `rmp_serde` without `serde_json::Map`
/// BTreeMap key re-sorting, staying compatible with order-sensitive `OrdMap::PartialEq`).
#[derive(Debug, Clone)]
enum PosVal {
    Null,
    Bool(bool),
    I64(i64),
    U64(u64),
    F64(f64),
    Str(String),
    Bytes(Vec<u8>),
    Array(Vec<PosVal>),
    Map(Vec<(String, PosVal)>),
}

impl PosVal {
    fn as_array(&self) -> Option<&[PosVal]> {
        match self {
            Self::Array(arr) => Some(arr.as_slice()),
            _ => None,
        }
    }

    fn to_json(&self) -> Value {
        match self {
            Self::Null => Value::Null,
            Self::Bool(b) => Value::Bool(*b),
            Self::I64(i) => json!(i),
            Self::U64(u) => json!(u),
            Self::F64(f) => json!(f),
            Self::Str(s) => Value::String(s.clone()),
            Self::Bytes(b) => Value::Array(b.iter().map(|v| json!(v)).collect()),
            Self::Array(a) => Value::Array(a.iter().map(Self::to_json).collect()),
            Self::Map(entries) => {
                let mut m = serde_json::Map::new();
                for (k, v) in entries {
                    m.insert(k.clone(), v.to_json());
                }
                Value::Object(m)
            }
        }
    }
}

/// Positional serializer mirroring `rmp_serde::encode::to_vec` (`SerializeStruct` -> array).
struct PosSer;

impl Serializer for PosSer {
    type Ok = PosVal;
    type Error = WireErr;
    type SerializeSeq = PosSeqSer;
    type SerializeTuple = PosSeqSer;
    type SerializeTupleStruct = PosSeqSer;
    type SerializeTupleVariant = PosSeqSer;
    type SerializeMap = PosMapSer;
    type SerializeStruct = PosSeqSer;
    type SerializeStructVariant = PosSeqSer;

    fn serialize_bool(self, v: bool) -> Result<PosVal, WireErr> {
        Ok(PosVal::Bool(v))
    }
    fn serialize_i8(self, v: i8) -> Result<PosVal, WireErr> {
        Ok(PosVal::I64(i64::from(v)))
    }
    fn serialize_i16(self, v: i16) -> Result<PosVal, WireErr> {
        Ok(PosVal::I64(i64::from(v)))
    }
    fn serialize_i32(self, v: i32) -> Result<PosVal, WireErr> {
        Ok(PosVal::I64(i64::from(v)))
    }
    fn serialize_i64(self, v: i64) -> Result<PosVal, WireErr> {
        Ok(PosVal::I64(v))
    }
    fn serialize_u8(self, v: u8) -> Result<PosVal, WireErr> {
        Ok(PosVal::U64(u64::from(v)))
    }
    fn serialize_u16(self, v: u16) -> Result<PosVal, WireErr> {
        Ok(PosVal::U64(u64::from(v)))
    }
    fn serialize_u32(self, v: u32) -> Result<PosVal, WireErr> {
        Ok(PosVal::U64(u64::from(v)))
    }
    fn serialize_u64(self, v: u64) -> Result<PosVal, WireErr> {
        Ok(PosVal::U64(v))
    }
    fn serialize_f32(self, v: f32) -> Result<PosVal, WireErr> {
        Ok(PosVal::F64(f64::from(v)))
    }
    fn serialize_f64(self, v: f64) -> Result<PosVal, WireErr> {
        Ok(PosVal::F64(v))
    }
    fn serialize_char(self, v: char) -> Result<PosVal, WireErr> {
        Ok(PosVal::Str(v.to_string()))
    }
    fn serialize_str(self, v: &str) -> Result<PosVal, WireErr> {
        Ok(PosVal::Str(v.to_owned()))
    }
    fn serialize_bytes(self, v: &[u8]) -> Result<PosVal, WireErr> {
        Ok(PosVal::Bytes(v.to_vec()))
    }
    fn serialize_none(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Null)
    }
    fn serialize_some<T: ?Sized + Serialize>(self, value: &T) -> Result<PosVal, WireErr> {
        value.serialize(self)
    }
    fn serialize_unit(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Null)
    }
    fn serialize_unit_struct(self, _: &'static str) -> Result<PosVal, WireErr> {
        Ok(PosVal::Null)
    }
    fn serialize_unit_variant(
        self,
        _: &'static str,
        _: u32,
        v: &'static str,
    ) -> Result<PosVal, WireErr> {
        Ok(PosVal::Str(v.to_owned()))
    }
    fn serialize_newtype_struct<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        value: &T,
    ) -> Result<PosVal, WireErr> {
        value.serialize(self)
    }
    fn serialize_newtype_variant<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        value: &T,
    ) -> Result<PosVal, WireErr> {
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
            entries: Vec::with_capacity(len.unwrap_or(0)),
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

struct PosSeqSer(Vec<PosVal>);

impl ser::SerializeSeq for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

impl ser::SerializeTuple for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_element<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

impl ser::SerializeTupleStruct for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

impl ser::SerializeTupleVariant for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(&mut self, value: &T) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

impl ser::SerializeStruct for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        _: &'static str,
        value: &T,
    ) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

impl ser::SerializeStructVariant for PosSeqSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        _: &'static str,
        value: &T,
    ) -> Result<(), WireErr> {
        self.0.push(value.serialize(PosSer)?);
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Array(self.0))
    }
}

struct PosMapSer {
    entries: Vec<(String, PosVal)>,
    key: Option<String>,
}

impl ser::SerializeMap for PosMapSer {
    type Ok = PosVal;
    type Error = WireErr;
    fn serialize_key<T: ?Sized + Serialize>(&mut self, key: &T) -> Result<(), WireErr> {
        let PosVal::Str(k) = key.serialize(PosSer)? else {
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
        self.entries.push((k, value.serialize(PosSer)?));
        Ok(())
    }
    fn end(self) -> Result<PosVal, WireErr> {
        Ok(PosVal::Map(self.entries))
    }
}

/// Top-level field-order recorder capturing exact emitted serde field names in wire order.
struct FieldOrderSer;
struct FieldOrderStruct(Vec<&'static str>);

impl ser::SerializeStruct for FieldOrderStruct {
    type Ok = Vec<&'static str>;
    type Error = WireErr;
    fn serialize_field<T: ?Sized + Serialize>(
        &mut self,
        key: &'static str,
        _value: &T,
    ) -> Result<(), WireErr> {
        self.0.push(key);
        Ok(())
    }
    fn end(self) -> Result<Vec<&'static str>, WireErr> {
        Ok(self.0)
    }
}

impl Serializer for FieldOrderSer {
    type Ok = Vec<&'static str>;
    type Error = WireErr;
    type SerializeSeq = ser::Impossible<Vec<&'static str>, WireErr>;
    type SerializeTuple = ser::Impossible<Vec<&'static str>, WireErr>;
    type SerializeTupleStruct = ser::Impossible<Vec<&'static str>, WireErr>;
    type SerializeTupleVariant = ser::Impossible<Vec<&'static str>, WireErr>;
    type SerializeMap = ser::Impossible<Vec<&'static str>, WireErr>;
    type SerializeStruct = FieldOrderStruct;
    type SerializeStructVariant = ser::Impossible<Vec<&'static str>, WireErr>;

    fn serialize_struct(self, _: &'static str, len: usize) -> Result<FieldOrderStruct, WireErr> {
        Ok(FieldOrderStruct(Vec::with_capacity(len)))
    }
    fn serialize_bool(self, _: bool) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_i8(self, _: i8) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_i16(self, _: i16) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_i32(self, _: i32) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_i64(self, _: i64) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_u8(self, _: u8) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_u16(self, _: u16) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_u32(self, _: u32) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_u64(self, _: u64) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_f32(self, _: f32) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_f64(self, _: f64) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_char(self, _: char) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_str(self, _: &str) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_bytes(self, _: &[u8]) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_none(self) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_some<T: ?Sized + Serialize>(self, _: &T) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_unit(self) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_unit_struct(self, _: &'static str) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_unit_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
    ) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_newtype_struct<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: &T,
    ) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_newtype_variant<T: ?Sized + Serialize>(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: &T,
    ) -> Result<Self::Ok, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_seq(self, _: Option<usize>) -> Result<Self::SerializeSeq, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_tuple(self, _: usize) -> Result<Self::SerializeTuple, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_tuple_struct(
        self,
        _: &'static str,
        _: usize,
    ) -> Result<Self::SerializeTupleStruct, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_tuple_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: usize,
    ) -> Result<Self::SerializeTupleVariant, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_map(self, _: Option<usize>) -> Result<Self::SerializeMap, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn serialize_struct_variant(
        self,
        _: &'static str,
        _: u32,
        _: &'static str,
        _: usize,
    ) -> Result<Self::SerializeStructVariant, WireErr> {
        Err(WireErr("expected struct".to_owned()))
    }
    fn is_human_readable(&self) -> bool {
        false
    }
}

/// Positional deserializer mirroring `rmp_serde::decode::from_slice`.
struct PosDe(PosVal);

impl<'de> Deserializer<'de> for PosDe {
    type Error = WireErr;

    fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            PosVal::Null => visitor.visit_unit(),
            PosVal::Bool(b) => visitor.visit_bool(b),
            PosVal::I64(i) => visitor.visit_i64(i),
            PosVal::U64(u) => visitor.visit_u64(u),
            PosVal::F64(f) => visitor.visit_f64(f),
            PosVal::Str(s) => visitor.visit_string(s),
            PosVal::Bytes(b) => visitor.visit_byte_buf(b),
            PosVal::Array(arr) => visitor.visit_seq(PosSeqDe(arr.into_iter())),
            PosVal::Map(entries) => visitor.visit_map(PosMapDe {
                iter: entries.into_iter(),
                val: None,
            }),
        }
    }

    fn deserialize_option<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            PosVal::Null => visitor.visit_none(),
            other => visitor.visit_some(PosDe(other)),
        }
    }

    fn deserialize_bytes<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, WireErr> {
        match self.0 {
            PosVal::Bytes(b) => visitor.visit_byte_buf(b),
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

struct PosSeqDe(std::vec::IntoIter<PosVal>);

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
    iter: std::vec::IntoIter<(String, PosVal)>,
    val: Option<PosVal>,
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
                seed.deserialize(PosDe(PosVal::Str(k))).map(Some)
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

fn check_skip_last_arity<T>(
    name: &str,
    empty: &T,
    populated: &T,
    skipped_field: &str,
) -> Result<(), String>
where
    T: Serialize + for<'de> Deserialize<'de> + PartialEq + fmt::Debug,
{
    let empty_fields = empty
        .serialize(FieldOrderSer)
        .map_err(|e| format!("{name} empty field order: {e}"))?;
    let pop_fields = populated
        .serialize(FieldOrderSer)
        .map_err(|e| format!("{name} populated field order: {e}"))?;

    assert_eq!(
        pop_fields.len(),
        empty_fields.len() + 1,
        "{name}: populated arity ({}) must equal empty arity ({}) + 1",
        pop_fields.len(),
        empty_fields.len()
    );
    assert_eq!(
        &pop_fields[..empty_fields.len()],
        empty_fields.as_slice(),
        "{name}: skip_serializing_if shifted a non-final field!"
    );
    assert_eq!(
        pop_fields.last().copied(),
        Some(skipped_field),
        "{name}: conditionally-skipped field must be strictly last"
    );

    let wire_empty = empty
        .serialize(PosSer)
        .map_err(|e| format!("{name} encode empty: {e}"))?;
    let arr_empty = wire_empty
        .as_array()
        .ok_or_else(|| format!("{name} empty positional array"))?;
    assert_eq!(arr_empty.len(), empty_fields.len(), "{name} empty len");
    let dec_empty =
        T::deserialize(PosDe(wire_empty)).map_err(|e| format!("{name} decode empty: {e}"))?;
    assert_eq!(&dec_empty, empty, "{name} empty roundtrip");

    let wire_pop = populated
        .serialize(PosSer)
        .map_err(|e| format!("{name} encode populated: {e}"))?;
    let arr_pop = wire_pop
        .as_array()
        .ok_or_else(|| format!("{name} populated positional array"))?;
    assert_eq!(arr_pop.len(), pop_fields.len(), "{name} populated len");
    let dec_pop =
        T::deserialize(PosDe(wire_pop)).map_err(|e| format!("{name} decode populated: {e}"))?;
    assert_eq!(&dec_pop, populated, "{name} populated roundtrip");
    Ok(())
}

fn sample_extras() -> OrdMap<String, Value> {
    // Non-alphabetical multi-key order verifies order-preserving map roundtrip (`RC-W3R5-09`).
    let mut extras = OrdMap::new();
    extras.insert("z_probe".to_owned(), json!(42));
    extras.insert("a_probe".to_owned(), json!(7));
    extras
}

#[test]
fn all_17_skip_serializing_if_structs_preserve_trailing_arity_and_roundtrip() {
    let mut checked = 0_usize;
    macro_rules! check_extras_record {
        ($ty:ty, $mutate:expr) => {{
            let mut empty = <$ty>::default();
            $mutate(&mut empty);
            let mut populated = empty.clone();
            populated.extras = sample_extras();
            check_skip_last_arity(stringify!($ty), &empty, &populated, "extras")
                .expect("skip_serializing_if arity check");
            checked += 1;
        }};
    }

    // 1..15: All 15 `extras: OrdMap<String, Value>` record structs
    check_extras_record!(ItemRecord, |r: &mut ItemRecord| {
        r.id = "i1".to_owned();
        r.wards = Some(json!(["ward_a"]));
    });
    check_extras_record!(SectRecord, |r: &mut SectRecord| {
        r.id = "s1".to_owned();
        r.compact_breach = Some(0.25);
    });
    check_extras_record!(ProvinceRecord, |r: &mut ProvinceRecord| {
        r.id = "v1".to_owned();
        r.p0 = Some(json!({"pop": 100}));
    });
    check_extras_record!(PlaceRecord, |r: &mut PlaceRecord| {
        r.id = "l1".to_owned();
        r.scars = Some(vec![json!("scar_a")]);
    });
    check_extras_record!(RegionRecord, |r: &mut RegionRecord| {
        r.id = "r1".to_owned();
        r.production_value = Some(json!({"grain": 10}));
    });
    check_extras_record!(TieRecord, |r: &mut TieRecord| {
        r.id = "t1".to_owned();
        r.outside_cap = Some(json!(true));
    });
    check_extras_record!(EventRecord, |r: &mut EventRecord| {
        r.id = "e1".to_owned();
        r.data = Some(json!({"kind": "duel"}));
    });
    check_extras_record!(AuctionRecord, |r: &mut AuctionRecord| {
        r.id = "c1".to_owned();
        r.resolved_lots = vec![json!({"lot": 1})];
    });
    check_extras_record!(RatingRecord, |r: &mut RatingRecord| {
        r.id = "p1".to_owned();
        r.kd_year = Some(json!(1200));
    });
    check_extras_record!(StandingRecord, |r: &mut StandingRecord| {
        r.id = "s1:p1".to_owned();
        r.contribution = 12.5;
    });
    check_extras_record!(GreatProjectRecord, |r: &mut GreatProjectRecord| {
        r.id = "l1".to_owned();
        r.lore_vi = Some("Cổ lô".to_owned());
    });
    check_extras_record!(EventFlagRecord, |r: &mut EventFlagRecord| {
        r.id = "flag:a".to_owned();
        r.hi = Some(9);
    });
    check_extras_record!(EventFollowupRecord, |r: &mut EventFollowupRecord| {
        r.id = "u1".to_owned();
        r.scopes = json!({"root": "p1"});
    });
    check_extras_record!(EventStoryRecord, |r: &mut EventStoryRecord| {
        r.id = "a1".to_owned();
        r.variables = json!({"stage": 2});
    });
    check_extras_record!(QuestBoardRecord, |r: &mut QuestBoardRecord| {
        r.id = "l1".to_owned();
        r.spent_pairs = json!({"p1|q1": 1});
    });

    // 16: `BtFateRecord` (`authored: Option<bool>` with `skip_serializing_if = "Option::is_none"`)
    {
        let empty = BtFateRecord {
            realm: Some(2),
            ok: Some(true),
            authored: None,
        };
        let populated = BtFateRecord {
            realm: Some(2),
            ok: Some(true),
            authored: Some(true),
        };
        check_skip_last_arity("BtFateRecord", &empty, &populated, "authored")
            .expect("BtFateRecord arity check");
        checked += 1;
    }

    // 17: `WorldNamedRecords` (`extras: OrdMap<String, OrdMap<String, Value>>`)
    {
        let mut empty = WorldNamedRecords::default();
        let mut sc = OrdMap::new();
        sc.insert("seen".to_owned(), json!(1));
        empty.w_scripted_events = Some(sc);
        let mut populated = empty.clone();
        let mut extra_row = OrdMap::new();
        extra_row.insert("id".to_owned(), json!("w_custom"));
        populated.extras.insert("w_custom".to_owned(), extra_row);
        check_skip_last_arity("WorldNamedRecords", &empty, &populated, "extras")
            .expect("WorldNamedRecords arity check");
        checked += 1;
    }

    assert_eq!(checked, 17, "must cover all 17 skip_serializing_if structs");

    // Source-level drift guard: fail CI if any 18th `skip_serializing_if` is added to `records*.rs`
    // without updating this positional arity suite.
    let src_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("src");
    let src_assets = FsAssetSource::new(src_dir.clone(), None);
    let mut skip_attr_count = 0_usize;
    for entry in std::fs::read_dir(&src_dir).expect("read sim-data/src") {
        let path = entry.expect("dir entry").path();
        let fname = path.file_name().and_then(|s| s.to_str()).unwrap_or("");
        if fname.starts_with("records") && fname.ends_with(".rs") {
            let bytes = src_assets.read_bytes(fname).expect("read records*.rs");
            let text = String::from_utf8(bytes).expect("records*.rs utf8");
            skip_attr_count += text
                .lines()
                .filter(|line| !line.trim_start().starts_with("//"))
                .map(|line| line.matches("skip_serializing_if").count())
                .sum::<usize>();
        }
    }
    assert_eq!(
        skip_attr_count, 17,
        "records*.rs skip_serializing_if count drifted from 17 (found {skip_attr_count}); update t123_positional_arity_guard.rs"
    );
}

/// Exact frozen 177-slot wire order of `PersonRecord` (`0..=176`), matching `save_sparse_people.rs`.
const PERSON_SLOTS_0_TO_176: [&str; 177] = [
    "id",
    "name",
    "nickname",
    "gender",
    "alive",
    "is_player",
    "is_beast",
    "age",
    "aged_old",
    "born_year",
    "death_year",
    "death_cause",
    "created_by",
    "visual_age_band",
    "origin",
    "archetype",
    "birth_mode",
    "role",
    "species",
    "portrait_path",
    "cast_key",
    "authored_rank",
    "build_source",
    "background",
    "canonical_dao",
    "scripted_dao",
    "dao_facet",
    "dao_lineage_id",
    "su_mon_lineage_id",
    "sect_id",
    "sect_rank",
    "last_sect_id",
    "last_sect_rank",
    "ever_joined_sect",
    "joined_season",
    "joined_year",
    "clan_id",
    "family_id",
    "location_id",
    "home_id",
    "birthplace",
    "owner_id",
    "parent_id",
    "co_parent_id",
    "master_id",
    "spouse_id",
    "marital_status",
    "romance_open",
    "late_spouse",
    "late_dao_lu",
    "past_spouses",
    "past_su_do",
    "served_under",
    "realm_index",
    "stage",
    "level",
    "level_peak",
    "tu_vi",
    "root",
    "linh_can",
    "thien_phu",
    "power",
    "vitality",
    "dan_doc",
    "tam_ma",
    "lifespan_bonus",
    "loyalty",
    "bond",
    "bond_years",
    "attitude",
    "prov",
    "stone_boost",
    "has_insight",
    "advance_insight_pp",
    "has_edge",
    "bt_fate",
    "bare_attempts",
    "failed_pills",
    "heart_demon_used",
    "talisman_used",
    "hoa_than_root_tier",
    "sun_dao_tam_realm_gained",
    "season_time_used",
    "injured_seasons",
    "injured_this_season",
    "hatched",
    "hatched_this_season",
    "active_in_combat",
    "is_natal",
    "natal_item_id",
    "natal_anchor_season",
    "natal_base_seasons",
    "natal_paused",
    "natal_seasons",
    "sealing_exhaustion_seasons",
    "sealing_job",
    "abode_grade",
    "abode_slot",
    "abode_unpaid",
    "last_feud_year",
    "last_talk_season",
    "last_trait_shift_season",
    "blink_year",
    "met_player",
    "visited",
    "cast_compacted",
    "compacted",
    "has_ledger_or_biography_milestone",
    "tree_baseline",
    "tree_points",
    "quest_tree_points_used",
    "quest_gain_total_w",
    "way_glimpses_used",
    "gp_st_raw_used",
    "gp_st_season",
    "estate_at_death",
    "main_tech",
    "second_tech",
    "aux_tech",
    "combat",
    "diagram",
    "diagram_preset_foreseen",
    "diagram_preset_ambush",
    "equipped",
    "equip_slots",
    "slotted_talismans",
    "slotted_phu_bao",
    "talisman_pouch",
    "techniques",
    "observer_watched",
    "deserted",
    "tree_nodes",
    "way_nodes_open",
    "ways_unlocked",
    "side_tree_ranks",
    "dao_do_masteries",
    "skills",
    "capabilities",
    "npc_traits",
    "traits",
    "perks",
    "tags",
    "beasts",
    "insect_colonies",
    "formations",
    "known_blueprints",
    "known_diagrams",
    "known_talisman_patterns",
    "breakthrough_ages",
    "attempt_log",
    "pill_uses",
    "cap_used",
    "fight_meters",
    "active_visits",
    "met_list",
    "tie_rows",
    "interaction_buffs",
    "interaction_flags",
    "tribulation_buffs",
    "quest_boons",
    "player_milestones",
    "wants",
    "secret",
    "secrets",
    "agent",
    "memories",
    "life_ledger",
    "extras",
    "gp_access_toggles",
    "bonus_mastery_points",
    "avatar_way_id",
    "prep_choice_presets",
    "stored_jade_art",
    "si_chosen_tag",
    "former_sect_id",
    "milestone_founded_clan",
    "signature_forged_item_name",
];

#[test]
fn person_record_slots_0_through_176_exact_wire_order_and_roundtrip() {
    let default_person = PersonRecord::default();
    let default_fields = default_person
        .serialize(FieldOrderSer)
        .expect("default person fields");
    assert_eq!(default_fields.len(), 177);
    assert_eq!(default_fields.as_slice(), PERSON_SLOTS_0_TO_176.as_slice());

    let populated = PersonRecord {
        id: "p777".to_owned(),
        name: "Tô Minh".to_owned(),
        alive: true,
        bt_fate: Some(BtFateRecord {
            realm: Some(3),
            ok: Some(true),
            authored: Some(false),
        }),
        tree_nodes: vec![1, 512, 70_000],
        extras: sample_extras(),
        gp_access_toggles: Some(json!({"dan_lo": true})),
        bonus_mastery_points: Some(4),
        avatar_way_id: Some("way_sword".to_owned()),
        prep_choice_presets: Some(json!({"duel": "fierce"})),
        stored_jade_art: Some("jade_slash".to_owned()),
        si_chosen_tag: Some("fire".to_owned()),
        former_sect_id: Some("s3".to_owned()),
        milestone_founded_clan: Some(true),
        signature_forged_item_name: Some("Cửu U Kiếm".to_owned()),
        ..PersonRecord::default()
    };
    let pop_fields = populated
        .serialize(FieldOrderSer)
        .expect("populated person fields");
    assert_eq!(pop_fields.as_slice(), PERSON_SLOTS_0_TO_176.as_slice());

    let wire = populated.serialize(PosSer).expect("encode populated");
    let mut legacy_slots = {
        let slots = wire.as_array().expect("positional array");
        assert_eq!(slots.len(), 177);
        assert_eq!(slots[0].to_json(), json!("p777"));
        assert_eq!(slots[75].to_json(), json!([3, true, false]));
        assert_eq!(slots[167].to_json(), json!({"z_probe": 42, "a_probe": 7}));
        assert_eq!(slots[176].to_json(), json!("Cửu U Kiếm"));
        slots[..168].to_vec()
    };

    let decoded = PersonRecord::deserialize(PosDe(wire)).expect("decode populated");
    assert_eq!(decoded, populated);

    // Truncated 168-slot legacy Tag-2 save: slot 167 = extras, slots 168..=176 default to None.
    legacy_slots[167] = PosVal::Map(vec![("v1_tag".to_owned(), PosVal::I64(9))]);
    let legacy =
        PersonRecord::deserialize(PosDe(PosVal::Array(legacy_slots))).expect("decode legacy 168");
    assert_eq!(legacy.extras.get("v1_tag"), Some(&json!(9)));
    assert_eq!(legacy.gp_access_toggles, None);
    assert_eq!(legacy.signature_forged_item_name, None);
}
