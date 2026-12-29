//! Typed simulation identifiers without implicit `Ord`.
//!
//! Legacy Godot code mixes numeric key sorting (`_id_key`) and lexicographic
//! string sorting (`"p10" < "p2"`). To prevent accidental ordering bugs, none
//! of these IDs derive `Ord` or `PartialOrd`; callers must explicitly choose
//! [`IdKey::cmp_numeric`] or [`IdKey::cmp_lex`].

use std::cmp::Ordering;
use std::fmt;
use std::num::NonZeroU32;
use std::str::FromStr;

use serde::{Deserialize, Deserializer, Serialize, Serializer};

use crate::error::SimError;

/// Parses canonical non-zero decimal digits (`[1-9][0-9]*` fitting in `u32`) without allocating.
#[inline]
#[must_use]
pub(crate) fn parse_canonical_nonzero_u32(digits: &str) -> Option<NonZeroU32> {
    let bytes = digits.as_bytes();
    if bytes.is_empty() || bytes.len() > 10 || bytes[0] == b'0' {
        return None;
    }
    let mut acc: u64 = 0;
    for &b in bytes {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return None;
        }
        acc = acc * 10 + u64::from(d);
    }
    u32::try_from(acc).ok().and_then(NonZeroU32::new)
}

/// Shared contract for dense, monotonic, non-reused entity identifiers.
pub trait IdKey: Copy + Eq + std::hash::Hash + fmt::Debug + fmt::Display {
    /// Canonical string prefix emitted by `Display` (for example `"p"`).
    const PREFIX: &'static str;

    /// Optional legacy alias prefix accepted by [`Self::parse_str`] and `FromStr`
    /// (for example `"prov"` for [`ProvinceId`] or `"pl"` for [`PlaceId`]).
    const LEGACY_PREFIX: Option<&'static str> = None;

    /// Raw positive 1-based integer value.
    fn get(self) -> u32;

    /// Constructs an ID from a raw 1-based integer, returning `None` for `0`.
    fn from_raw(raw: u32) -> Option<Self>;

    /// Zero-allocation parser accepting [`Self::PREFIX`] (and [`Self::LEGACY_PREFIX`] if defined)
    /// followed by canonical non-zero ASCII digits without leading zeros.
    #[inline]
    #[must_use]
    fn parse_str(raw: &str) -> Option<Self> {
        let digits = raw
            .strip_prefix(Self::PREFIX)
            .or_else(|| Self::LEGACY_PREFIX.and_then(|legacy| raw.strip_prefix(legacy)))?;
        let nz = parse_canonical_nonzero_u32(digits)?;
        Self::from_raw(nz.get())
    }

    /// Zero-allocation canonical match check equivalent to `raw == self.to_string()`.
    #[inline]
    #[must_use]
    fn matches_str(self, raw: &str) -> bool {
        raw.strip_prefix(Self::PREFIX)
            .and_then(parse_canonical_nonzero_u32)
            .is_some_and(|nz| nz.get() == self.get())
    }

    /// Numeric comparison matching Godot's `_id_key` (`p2 < p10`).
    fn cmp_numeric(self, other: Self) -> Ordering {
        self.get().cmp(&other.get())
    }

    /// Lexicographic comparison on canonical string form (`"p10" < "p2"`).
    fn cmp_lex(self, other: Self) -> Ordering {
        cmp_u32_lex(self.get(), other.get())
    }
}

/// Parses an ID with an explicit prefix (`"v12"` -> `ProvinceId(12)`), without heap allocation.
///
/// Strictly matches only the exact `prefix` argument and does **not** accept
/// [`IdKey::LEGACY_PREFIX`] aliases (use [`IdKey::parse_str`] or `FromStr` when legacy
/// `"pl"`/`"prov"` aliases should be accepted). Rejects leading zeros, `+`/`-` signs,
/// and non-ASCII digits.
#[inline]
#[must_use]
pub fn parse_prefixed_id<Id: IdKey>(prefix: &str, raw: &str) -> Option<Id> {
    let digits = raw.strip_prefix(prefix)?;
    let nz = parse_canonical_nonzero_u32(digits)?;
    Id::from_raw(nz.get())
}

/// Compares the decimal representations of two `u32` values without allocating.
fn cmp_u32_lex(a: u32, b: u32) -> Ordering {
    let mut abuf = [0u8; 10];
    let mut bbuf = [0u8; 10];
    let astr = write_u32_ascii(a, &mut abuf);
    let bstr = write_u32_ascii(b, &mut bbuf);
    astr.cmp(bstr)
}

fn write_u32_ascii(mut val: u32, buf: &mut [u8; 10]) -> &[u8] {
    if val == 0 {
        buf[9] = b'0';
        return &buf[9..];
    }
    let mut idx = 10usize;
    while val > 0 {
        idx -= 1;
        buf[idx] = b'0' + (val % 10) as u8;
        val /= 10;
    }
    &buf[idx..]
}

macro_rules! opt_legacy_prefix {
    () => {
        None
    };
    ($legacy:literal) => {
        Some($legacy)
    };
}

macro_rules! define_id {
    ($(#[$meta:meta])* $name:ident, prefix = $prefix:literal $(, legacy = $legacy:literal)?) => {
        $(#[$meta])*
        #[derive(Clone, Copy, PartialEq, Eq, Hash)]
        pub struct $name(NonZeroU32);

        impl $name {
            /// Wraps a [`NonZeroU32`] directly.
            #[must_use]
            pub const fn new(value: NonZeroU32) -> Self {
                Self(value)
            }

            /// Creates an ID from a positive `u32`, returning `None` if `raw == 0`.
            #[must_use]
            pub const fn from_u32(raw: u32) -> Option<Self> {
                match NonZeroU32::new(raw) {
                    Some(v) => Some(Self(v)),
                    None => None,
                }
            }

            /// Underlying non-zero integer value.
            #[must_use]
            pub const fn as_u32(self) -> u32 {
                self.0.get()
            }

            /// Numeric comparison matching Godot's `_id_key`.
            #[must_use]
            pub fn cmp_numeric(self, other: Self) -> Ordering {
                self.0.get().cmp(&other.0.get())
            }

            /// Lexicographic comparison on canonical string form.
            #[must_use]
            pub fn cmp_lex(self, other: Self) -> Ordering {
                cmp_u32_lex(self.0.get(), other.0.get())
            }
        }

        impl IdKey for $name {
            const PREFIX: &'static str = $prefix;
            const LEGACY_PREFIX: Option<&'static str> = opt_legacy_prefix!($($legacy)?);

            fn get(self) -> u32 {
                self.0.get()
            }

            fn from_raw(raw: u32) -> Option<Self> {
                Self::from_u32(raw)
            }
        }

        impl fmt::Display for $name {
            fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                f.write_str($prefix)?;
                write!(f, "{}", self.0.get())
            }
        }

        impl fmt::Debug for $name {
            fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                fmt::Display::fmt(self, f)
            }
        }

        impl FromStr for $name {
            type Err = SimError;

            fn from_str(raw: &str) -> Result<Self, Self::Err> {
                <Self as IdKey>::parse_str(raw).ok_or_else(|| SimError::InvalidId {
                    expected_prefix: $prefix,
                    raw: raw.to_owned(),
                })
            }
        }

        impl Serialize for $name {
            fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
                serializer.collect_str(self)
            }
        }

        impl<'de> Deserialize<'de> for $name {
            fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
                struct IdVisitor;
                impl<'de> serde::de::Visitor<'de> for IdVisitor {
                    type Value = $name;

                    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                        write!(f, "identifier with prefix '{}'", $prefix)
                    }

                    fn visit_str<E: serde::de::Error>(self, v: &str) -> Result<Self::Value, E> {
                        v.parse().map_err(E::custom)
                    }
                }
                deserializer.deserialize_str(IdVisitor)
            }
        }
    };
}

define_id!(
    /// Identifier for a person/cultivator (`"p123"`). Does not implement `Ord`.
    PersonId,
    prefix = "p"
);
define_id!(
    /// Identifier for a sect (`"s123"`). Does not implement `Ord`.
    SectId,
    prefix = "s"
);
define_id!(
    /// Identifier for a province (`"v123"`, also parses `"prov123"`). Does not implement `Ord`.
    ProvinceId,
    prefix = "v",
    legacy = "prov"
);
define_id!(
    /// Identifier for a region (`"r123"`). Does not implement `Ord`.
    RegionId,
    prefix = "r"
);
define_id!(
    /// Identifier for a place/location (`"l123"`, also parses `"pl123"`). Does not implement `Ord`.
    PlaceId,
    prefix = "l",
    legacy = "pl"
);
define_id!(
    /// Identifier for a clan (`"cl123"`). Does not implement `Ord`.
    ClanId,
    prefix = "cl"
);
define_id!(
    /// Identifier for a spirit beast (`"bs123"`). Does not implement `Ord`.
    BeastId,
    prefix = "bs"
);
define_id!(
    /// Identifier for an item instance (`"i123"`). Does not implement `Ord`.
    ItemId,
    prefix = "i"
);
define_id!(
    /// Identifier for a scheduled or historical event (`"e123"`). Does not implement `Ord`.
    EventId,
    prefix = "e"
);
define_id!(
    /// Identifier for a live event instance (`"ei123"`). Does not implement `Ord`.
    EventInstanceId,
    prefix = "ei"
);
define_id!(
    /// Identifier for an NPC narrative arc (`"arc123"`). Does not implement `Ord`.
    ArcId,
    prefix = "arc"
);
define_id!(
    /// Identifier for a relationship tie (`"t123"`). Does not implement `Ord`.
    TieId,
    prefix = "t"
);
define_id!(
    /// Identifier for an auction record (`"c123"`). Does not implement `Ord`.
    AuctionId,
    prefix = "c"
);
define_id!(
    /// Identifier for a sect/regional war record (`"war123"`). Does not implement `Ord`.
    WarId,
    prefix = "war"
);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn person_id_display_parse_and_ordering() {
        let p2: PersonId = "p2".parse().unwrap();
        let p10: PersonId = "p10".parse().unwrap();
        assert_eq!(p2.to_string(), "p2");
        assert_eq!(p10.to_string(), "p10");
        assert!(p2.matches_str("p2"));
        assert!(!p2.matches_str("p02"));
        assert!(!p2.matches_str("p10"));
        assert!(!p2.matches_str("s2"));
        assert_eq!(p2.cmp_numeric(p10), Ordering::Less);
        assert_eq!(p10.cmp_lex(p2), Ordering::Less);
        assert!("p0".parse::<PersonId>().is_err());
        assert!("p02".parse::<PersonId>().is_err());
        assert!("p+2".parse::<PersonId>().is_err());
        assert!("p4294967296".parse::<PersonId>().is_err());
        assert_eq!("p4294967295".parse::<PersonId>().unwrap().get(), u32::MAX);
        assert!("s2".parse::<PersonId>().is_err());
    }

    #[test]
    fn extended_ids_roundtrip() {
        assert_eq!("cl42".parse::<ClanId>().unwrap().to_string(), "cl42");
        assert_eq!("bs7".parse::<BeastId>().unwrap().to_string(), "bs7");
        assert_eq!(
            "ei99".parse::<EventInstanceId>().unwrap().to_string(),
            "ei99"
        );
        assert_eq!("arc3".parse::<ArcId>().unwrap().to_string(), "arc3");
        assert_eq!("war12".parse::<WarId>().unwrap().to_string(), "war12");
    }

    #[test]
    fn province_place_auction_use_save_prefixes_and_accept_legacy() {
        for (canonical, legacy) in [("v12", "prov12"), ("v705", "prov705")] {
            let parsed = canonical.parse::<ProvinceId>().unwrap();
            assert_eq!(parsed.to_string(), canonical);
            assert!(parsed.matches_str(canonical));
            assert!(!parsed.matches_str(legacy));
            assert_eq!(legacy.parse::<ProvinceId>().unwrap().to_string(), canonical);
            assert_eq!(parse_prefixed_id::<ProvinceId>("v", legacy), None);
            assert_eq!(
                parse_prefixed_id::<ProvinceId>("prov", legacy),
                Some(parsed)
            );
        }
        let l220 = "l220".parse::<PlaceId>().unwrap();
        assert_eq!(l220.to_string(), "l220");
        assert_eq!("pl220".parse::<PlaceId>().unwrap(), l220);
        assert_eq!(parse_prefixed_id::<PlaceId>("l", "pl220"), None);
        assert_eq!(parse_prefixed_id::<PlaceId>("pl", "pl220"), Some(l220));
        assert_eq!("c7".parse::<AuctionId>().unwrap().to_string(), "c7");
        assert_eq!(parse_prefixed_id::<AuctionId>("a", "a7").unwrap().get(), 7);
        assert!(
            "a7".parse::<AuctionId>().is_err(),
            "legacy 'a' prefix collides with event_stories"
        );
        assert_eq!(
            (ProvinceId::PREFIX, PlaceId::PREFIX, AuctionId::PREFIX),
            ("v", "l", "c")
        );

        for bad in ["l0", "l03", "cl3", "p3", "l", "pl", "pl03", "prov0"] {
            assert!(bad.parse::<PlaceId>().is_err(), "{bad} must not parse");
        }
        assert!("cl3".parse::<AuctionId>().is_err());
        assert!("arc3".parse::<AuctionId>().is_err());
    }
}
