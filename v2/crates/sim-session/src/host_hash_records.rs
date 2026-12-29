//! Allocation-free serde-driven record hasher for `recompute_sim_hash` (`RC15-5A-08`).
//!
//! Every serialized field of a record is mixed into the FNV-1a state, so newly added mutable
//! gameplay fields can never silently drop out of `sim_hash`. ADR-0007/0017 exclusions are
//! enforced by name: `frontend`, `playthrough_id`, `rating_mirror_*`, and `__divine_*` keys.

use std::fmt;

use serde::Serialize;
use serde::ser::{self, Impossible};

const FNV_PRIME: u64 = 0x0000_0100_0000_01b3;

/// Field/key names never mixed into `sim_hash` (presentation, identity, observer-only, or process-local).
fn is_excluded_key(k: &str) -> bool {
    k == "frontend"
        || k == "playthrough_id"
        || k == "observer_watched"
        || k.starts_with("rating_mirror")
        || k.starts_with("__divine_")
}

/// Never-produced error type required by [`serde::Serializer`].
#[derive(Debug)]
pub(super) struct HashErr;

impl fmt::Display for HashErr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("hash serializer")
    }
}

impl std::error::Error for HashErr {}

impl ser::Error for HashErr {
    fn custom<T: fmt::Display>(_msg: T) -> Self {
        Self
    }
}

/// FNV-1a accumulator driven by serde.
pub(super) struct Hasher {
    h: u64,
}

impl Hasher {
    #[inline]
    fn mix(&mut self, v: u64) {
        self.h = (self.h ^ v).wrapping_mul(FNV_PRIME);
    }

    fn bytes(&mut self, tag: u64, b: &[u8]) {
        self.mix(tag);
        self.mix(b.len() as u64);
        let (chunks, rem) = b.as_chunks::<8>();
        for c in chunks {
            self.mix(u64::from_le_bytes(*c));
        }
        if !rem.is_empty() {
            let mut tail = [0_u8; 8];
            tail[..rem.len()].copy_from_slice(rem);
            self.mix(u64::from_le_bytes(tail));
        }
    }
}

/// Mixes the full serde representation of `v` into `h` (minus excluded keys).
pub(super) fn hash_serde<T: Serialize + ?Sized>(h: u64, v: &T) -> u64 {
    let mut s = Hasher { h };
    if v.serialize(&mut s).is_err() {
        s.mix(0xdead);
    }
    s.h
}

/// Compound serializer state; `skip` drops the value following an excluded map key.
pub(super) struct Compound<'a> {
    s: &'a mut Hasher,
    skip: bool,
}

impl<'a> ser::Serializer for &'a mut Hasher {
    type Ok = ();
    type Error = HashErr;
    type SerializeSeq = Compound<'a>;
    type SerializeTuple = Compound<'a>;
    type SerializeTupleStruct = Compound<'a>;
    type SerializeTupleVariant = Compound<'a>;
    type SerializeMap = Compound<'a>;
    type SerializeStruct = Compound<'a>;
    type SerializeStructVariant = Compound<'a>;

    fn serialize_bool(self, v: bool) -> Result<(), HashErr> {
        self.mix(0x101 + u64::from(v));
        Ok(())
    }
    fn serialize_i8(self, v: i8) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_i16(self, v: i16) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_i32(self, v: i32) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_i64(self, v: i64) -> Result<(), HashErr> {
        self.mix(0x201);
        self.mix(v as u64);
        Ok(())
    }
    fn serialize_u8(self, v: u8) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_u16(self, v: u16) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_u32(self, v: u32) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(v))
    }
    fn serialize_u64(self, v: u64) -> Result<(), HashErr> {
        match i64::try_from(v) {
            Ok(i) => self.serialize_i64(i),
            Err(_) => {
                self.mix(0x202);
                self.mix(v);
                Ok(())
            }
        }
    }
    fn serialize_f32(self, v: f32) -> Result<(), HashErr> {
        self.serialize_f64(f64::from(v))
    }
    fn serialize_f64(self, v: f64) -> Result<(), HashErr> {
        self.mix(0x203);
        self.mix(sim_core::gmath::norm_zero(v).to_bits());
        Ok(())
    }
    fn serialize_char(self, v: char) -> Result<(), HashErr> {
        self.serialize_i64(i64::from(u32::from(v)))
    }
    fn serialize_str(self, v: &str) -> Result<(), HashErr> {
        self.bytes(0x300, v.as_bytes());
        Ok(())
    }
    fn serialize_bytes(self, v: &[u8]) -> Result<(), HashErr> {
        self.bytes(0x301, v);
        Ok(())
    }
    fn serialize_none(self) -> Result<(), HashErr> {
        self.mix(0x100);
        Ok(())
    }
    fn serialize_some<T: Serialize + ?Sized>(self, value: &T) -> Result<(), HashErr> {
        self.mix(0x102);
        value.serialize(self)
    }
    fn serialize_unit(self) -> Result<(), HashErr> {
        self.mix(0x103);
        Ok(())
    }
    fn serialize_unit_struct(self, _name: &'static str) -> Result<(), HashErr> {
        self.serialize_unit()
    }
    fn serialize_unit_variant(
        self,
        _name: &'static str,
        idx: u32,
        _variant: &'static str,
    ) -> Result<(), HashErr> {
        self.mix(0x400 + u64::from(idx));
        Ok(())
    }
    fn serialize_newtype_struct<T: Serialize + ?Sized>(
        self,
        _name: &'static str,
        value: &T,
    ) -> Result<(), HashErr> {
        value.serialize(self)
    }
    fn serialize_newtype_variant<T: Serialize + ?Sized>(
        self,
        _name: &'static str,
        idx: u32,
        _variant: &'static str,
        value: &T,
    ) -> Result<(), HashErr> {
        self.mix(0x400 + u64::from(idx));
        value.serialize(self)
    }
    fn serialize_seq(self, len: Option<usize>) -> Result<Compound<'a>, HashErr> {
        self.mix(0x500);
        self.mix(len.map_or(u64::MAX, |l| l as u64));
        Ok(Compound {
            s: self,
            skip: false,
        })
    }
    fn serialize_tuple(self, len: usize) -> Result<Compound<'a>, HashErr> {
        self.serialize_seq(Some(len))
    }
    fn serialize_tuple_struct(
        self,
        _name: &'static str,
        len: usize,
    ) -> Result<Compound<'a>, HashErr> {
        self.serialize_seq(Some(len))
    }
    fn serialize_tuple_variant(
        self,
        _name: &'static str,
        idx: u32,
        _variant: &'static str,
        len: usize,
    ) -> Result<Compound<'a>, HashErr> {
        self.mix(0x400 + u64::from(idx));
        self.serialize_seq(Some(len))
    }
    fn serialize_map(self, _len: Option<usize>) -> Result<Compound<'a>, HashErr> {
        self.mix(0x600);
        Ok(Compound {
            s: self,
            skip: false,
        })
    }
    fn serialize_struct(self, _name: &'static str, _len: usize) -> Result<Compound<'a>, HashErr> {
        self.serialize_map(None)
    }
    fn serialize_struct_variant(
        self,
        _name: &'static str,
        idx: u32,
        _variant: &'static str,
        _len: usize,
    ) -> Result<Compound<'a>, HashErr> {
        self.mix(0x400 + u64::from(idx));
        self.serialize_map(None)
    }
}

impl ser::SerializeSeq for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_element<T: Serialize + ?Sized>(&mut self, value: &T) -> Result<(), HashErr> {
        value.serialize(&mut *self.s)
    }
    fn end(self) -> Result<(), HashErr> {
        self.s.mix(0x5ff);
        Ok(())
    }
}

impl ser::SerializeTuple for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_element<T: Serialize + ?Sized>(&mut self, value: &T) -> Result<(), HashErr> {
        value.serialize(&mut *self.s)
    }
    fn end(self) -> Result<(), HashErr> {
        ser::SerializeSeq::end(self)
    }
}

impl ser::SerializeTupleStruct for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_field<T: Serialize + ?Sized>(&mut self, value: &T) -> Result<(), HashErr> {
        value.serialize(&mut *self.s)
    }
    fn end(self) -> Result<(), HashErr> {
        ser::SerializeSeq::end(self)
    }
}

impl ser::SerializeTupleVariant for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_field<T: Serialize + ?Sized>(&mut self, value: &T) -> Result<(), HashErr> {
        value.serialize(&mut *self.s)
    }
    fn end(self) -> Result<(), HashErr> {
        ser::SerializeSeq::end(self)
    }
}

impl ser::SerializeMap for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_key<T: Serialize + ?Sized>(&mut self, key: &T) -> Result<(), HashErr> {
        self.skip = key.serialize(ExclCheck).unwrap_or(false);
        if self.skip {
            Ok(())
        } else {
            key.serialize(&mut *self.s)
        }
    }
    fn serialize_value<T: Serialize + ?Sized>(&mut self, value: &T) -> Result<(), HashErr> {
        if std::mem::take(&mut self.skip) {
            Ok(())
        } else {
            value.serialize(&mut *self.s)
        }
    }
    fn end(self) -> Result<(), HashErr> {
        self.s.mix(0x6ff);
        Ok(())
    }
}

impl ser::SerializeStruct for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_field<T: Serialize + ?Sized>(
        &mut self,
        key: &'static str,
        value: &T,
    ) -> Result<(), HashErr> {
        if is_excluded_key(key) {
            return Ok(());
        }
        self.s.bytes(0x302, key.as_bytes());
        value.serialize(&mut *self.s)
    }
    fn end(self) -> Result<(), HashErr> {
        ser::SerializeMap::end(self)
    }
}

impl ser::SerializeStructVariant for Compound<'_> {
    type Ok = ();
    type Error = HashErr;
    fn serialize_field<T: Serialize + ?Sized>(
        &mut self,
        key: &'static str,
        value: &T,
    ) -> Result<(), HashErr> {
        ser::SerializeStruct::serialize_field(self, key, value)
    }
    fn end(self) -> Result<(), HashErr> {
        ser::SerializeMap::end(self)
    }
}

/// Key probe returning `true` only for excluded string keys (non-string keys never excluded).
struct ExclCheck;

impl ser::Serializer for ExclCheck {
    type Ok = bool;
    type Error = HashErr;
    type SerializeSeq = Impossible<bool, HashErr>;
    type SerializeTuple = Impossible<bool, HashErr>;
    type SerializeTupleStruct = Impossible<bool, HashErr>;
    type SerializeTupleVariant = Impossible<bool, HashErr>;
    type SerializeMap = Impossible<bool, HashErr>;
    type SerializeStruct = Impossible<bool, HashErr>;
    type SerializeStructVariant = Impossible<bool, HashErr>;

    fn serialize_str(self, v: &str) -> Result<bool, HashErr> {
        Ok(is_excluded_key(v))
    }
    fn serialize_bool(self, _v: bool) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_i8(self, _v: i8) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_i16(self, _v: i16) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_i32(self, _v: i32) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_i64(self, _v: i64) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_u8(self, _v: u8) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_u16(self, _v: u16) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_u32(self, _v: u32) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_u64(self, _v: u64) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_f32(self, _v: f32) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_f64(self, _v: f64) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_char(self, _v: char) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_bytes(self, _v: &[u8]) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_none(self) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_some<T: Serialize + ?Sized>(self, value: &T) -> Result<bool, HashErr> {
        value.serialize(self)
    }
    fn serialize_unit(self) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_unit_struct(self, _name: &'static str) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_unit_variant(
        self,
        _name: &'static str,
        _idx: u32,
        _variant: &'static str,
    ) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_newtype_struct<T: Serialize + ?Sized>(
        self,
        _name: &'static str,
        value: &T,
    ) -> Result<bool, HashErr> {
        value.serialize(self)
    }
    fn serialize_newtype_variant<T: Serialize + ?Sized>(
        self,
        _name: &'static str,
        _idx: u32,
        _variant: &'static str,
        _value: &T,
    ) -> Result<bool, HashErr> {
        Ok(false)
    }
    fn serialize_seq(self, _len: Option<usize>) -> Result<Self::SerializeSeq, HashErr> {
        Err(HashErr)
    }
    fn serialize_tuple(self, _len: usize) -> Result<Self::SerializeTuple, HashErr> {
        Err(HashErr)
    }
    fn serialize_tuple_struct(
        self,
        _name: &'static str,
        _len: usize,
    ) -> Result<Self::SerializeTupleStruct, HashErr> {
        Err(HashErr)
    }
    fn serialize_tuple_variant(
        self,
        _name: &'static str,
        _idx: u32,
        _variant: &'static str,
        _len: usize,
    ) -> Result<Self::SerializeTupleVariant, HashErr> {
        Err(HashErr)
    }
    fn serialize_map(self, _len: Option<usize>) -> Result<Self::SerializeMap, HashErr> {
        Err(HashErr)
    }
    fn serialize_struct(
        self,
        _name: &'static str,
        _len: usize,
    ) -> Result<Self::SerializeStruct, HashErr> {
        Err(HashErr)
    }
    fn serialize_struct_variant(
        self,
        _name: &'static str,
        _idx: u32,
        _variant: &'static str,
        _len: usize,
    ) -> Result<Self::SerializeStructVariant, HashErr> {
        Err(HashErr)
    }
}
