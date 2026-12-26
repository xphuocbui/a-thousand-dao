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

/// Shared contract for dense, monotonic, non-reused entity identifiers.
pub trait IdKey: Copy + Eq + std::hash::Hash + fmt::Debug + fmt::Display {
    /// Canonical string prefix emitted by `Display` (for example `"p"`).
    const PREFIX: &'static str;

    /// Raw positive 1-based integer value.
    fn get(self) -> u32;

    /// Constructs an ID from a raw 1-based integer, returning `None` for `0`.
    fn from_raw(raw: u32) -> Option<Self>;

    /// Numeric comparison matching Godot's `_id_key` (`p2 < p10`).
    fn cmp_numeric(self, other: Self) -> Ordering {
        self.get().cmp(&other.get())
    }

    /// Lexicographic comparison on canonical string form (`"p10" < "p2"`).
    fn cmp_lex(self, other: Self) -> Ordering {
        cmp_u32_lex(self.get(), other.get())
    }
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
                let digits = raw
                    .strip_prefix($prefix)
                    $(.or_else(|| raw.strip_prefix($legacy)))?
                    .ok_or_else(|| SimError::InvalidId {
                        expected_prefix: $prefix,
                        raw: raw.to_owned(),
                    })?;
                if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
                    return Err(SimError::InvalidId {
                        expected_prefix: $prefix,
                        raw: raw.to_owned(),
                    });
                }
                let parsed: u32 = digits.parse().map_err(|_| SimError::InvalidId {
                    expected_prefix: $prefix,
                    raw: raw.to_owned(),
                })?;
                let nz = NonZeroU32::new(parsed).ok_or_else(|| SimError::InvalidId {
                    expected_prefix: $prefix,
                    raw: raw.to_owned(),
                })?;
                if nz.get().to_string() != digits {
                    return Err(SimError::InvalidId {
                        expected_prefix: $prefix,
                        raw: raw.to_owned(),
                    });
                }
                Ok(Self(nz))
            }
        }

        impl Serialize for $name {
            fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
                serializer.collect_str(self)
            }
        }

        impl<'de> Deserialize<'de> for $name {
            fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
                let s = String::deserialize(deserializer)?;
                s.parse().map_err(serde::de::Error::custom)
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
        assert_eq!(p2.cmp_numeric(p10), Ordering::Less);
        assert_eq!(p10.cmp_lex(p2), Ordering::Less);
        assert!("p0".parse::<PersonId>().is_err());
        assert!("p02".parse::<PersonId>().is_err());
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
            assert_eq!(
                canonical.parse::<ProvinceId>().unwrap().to_string(),
                canonical
            );
            assert_eq!(legacy.parse::<ProvinceId>().unwrap().to_string(), canonical);
        }
        assert_eq!("l220".parse::<PlaceId>().unwrap().to_string(), "l220");
        assert_eq!("pl220".parse::<PlaceId>().unwrap().to_string(), "l220");
        assert_eq!("c7".parse::<AuctionId>().unwrap().to_string(), "c7");
        assert!(
            "a7".parse::<AuctionId>().is_err(),
            "legacy 'a' prefix collides with event_stories"
        );
        assert_eq!(
            (ProvinceId::PREFIX, PlaceId::PREFIX, AuctionId::PREFIX),
            ("v", "l", "c")
        );

        for bad in ["l0", "l03", "cl3", "p3", "l", "pl"] {
            assert!(bad.parse::<PlaceId>().is_err(), "{bad} must not parse");
        }
        assert!("cl3".parse::<AuctionId>().is_err());
        assert!("arc3".parse::<AuctionId>().is_err());
    }
}
