//! Static bitflags, tag masks, keystone safety tables, and capability incompatibility masks
//! ported verbatim from `native/fight_core/src/dao_do_allocator.h` and `native_dao_do_allocator.gd`.

use sim_core::OrdMap;

// 37 build-profile flags (bits 0..=36).
/// Enables build-profile filtering and scoring.
pub const PROF_ACTIVE: u64 = 1 << 0;
/// Forbids allocating any keystone.
pub const PROF_FORBID_KEYSTONES: u64 = 1 << 1;
/// Limits allocation to at most one keystone total.
pub const PROF_LIMIT_ONE_KEYSTONE: u64 = 1 << 2;
/// Character commands more than one active companion.
pub const PROF_MULTI_COMPANION: u64 = 1 << 3;
/// Character commands at least one companion.
pub const PROF_HAS_COMPANION: u64 = 1 << 4;
/// Build uses healing arts/effects.
pub const PROF_HAS_HEAL: u64 = 1 << 5;
/// Build uses curse statuses/arts.
pub const PROF_HAS_CURSE: u64 = 1 << 6;
/// Build applies statuses.
pub const PROF_HAS_STATUS: u64 = 1 << 7;
/// Build uses wards or shields.
pub const PROF_HAS_WARD: u64 = 1 << 8;
/// Build uses reserve arts/effects.
pub const PROF_HAS_RESERVE: u64 = 1 << 9;
/// Build has at least one active combat art.
pub const PROF_HAS_BUILD_ARTS: u64 = 1 << 10;
/// Build invests in block rating or wears a shield.
pub const PROF_KS_NO_BLOCK: u64 = 1 << 11;
/// Build invests in evade.
pub const PROF_KS_NO_EVADE: u64 = 1 << 12;
/// Build pays HP costs on arts.
pub const PROF_KS_HAS_HP_COST: u64 = 1 << 13;
/// Build equips 3+ gear pieces.
pub const PROF_KS_HEAVY_GEAR: u64 = 1 << 14;
/// Build inflicts `exposed`.
pub const PROF_KS_HAS_EXPOSED: u64 = 1 << 15;
/// Build inflicts burn stacks/debuffs.
pub const PROF_KS_HAS_BURN: u64 = 1 << 16;
/// Build uses Wood buffs.
pub const PROF_KS_HAS_WOOD_BUFF: u64 = 1 << 17;
/// Build uses Wood debuffs.
pub const PROF_KS_HAS_WOOD_DEBUFF: u64 = 1 << 18;
/// Build uses Ice/cold effects.
pub const PROF_KS_HAS_ICE: u64 = 1 << 19;
/// All active arts are sword arts.
pub const PROF_KS_ALL_SWORD: u64 = 1 << 20;
/// Build uses talismans.
pub const PROF_KS_HAS_TALISMAN: u64 = 1 << 21;
/// Build uses songs.
pub const PROF_KS_HAS_SONG: u64 = 1 << 22;
/// Build uses combat formations.
pub const PROF_KS_HAS_FORMATION: u64 = 1 << 23;
/// Build uses pills/alchemy heavily.
pub const PROF_KS_HAS_PILL: u64 = 1 << 24;
/// Build activates an item set bonus.
pub const PROF_KS_HAS_SET: u64 = 1 << 25;
/// Build slots 2+ heal arts.
pub const PROF_KS_HEAVY_HEAL: u64 = 1 << 26;
/// Build slots more than 4 active arts.
pub const PROF_KS_MANY_ARTS: u64 = 1 << 27;
/// Boosts synergistic first keystone scoring.
pub const PROF_BOOST_SYNERGY_KS: u64 = 1 << 28;
/// Block stat is closed by a held keystone/effect.
pub const PROF_CLOSED_BLOCK: u64 = 1 << 29;
/// Evade stat is closed by a held keystone/effect.
pub const PROF_CLOSED_EVADE: u64 = 1 << 30;
/// Crit stat is closed by a held keystone/effect.
pub const PROF_CLOSED_CRIT: u64 = 1 << 31;
/// Ward stat is closed by a held keystone/effect.
pub const PROF_CLOSED_WARD: u64 = 1 << 32;
/// Heal stat is closed by a held keystone/effect.
pub const PROF_CLOSED_HEAL: u64 = 1 << 33;
/// Art speed stat is closed by a held keystone/effect.
pub const PROF_CLOSED_ART_SPEED: u64 = 1 << 34;
/// Build uses Water buff or debuff stacks.
pub const PROF_KS_HAS_WATER_STACK: u64 = 1 << 35;
/// Build uses Water buffs.
pub const PROF_KS_HAS_WATER_BUFF: u64 = 1 << 36;

// Canonical 31-bit combat tag bitmask (bits 0..=30).
/// Metal element tag (`kim`).
pub const TAG_METAL: u32 = 1 << 0;
/// Wood element tag (`moc`).
pub const TAG_WOOD: u32 = 1 << 1;
/// Water element tag (`thuy`).
pub const TAG_WATER: u32 = 1 << 2;
/// Fire element tag (`hoa`).
pub const TAG_FIRE: u32 = 1 << 3;
/// Earth element tag (`tho`).
pub const TAG_EARTH: u32 = 1 << 4;
/// Ice element tag (`bang`).
pub const TAG_ICE: u32 = 1 << 5;
/// Thunder element tag (`loi`).
pub const TAG_THUNDER: u32 = 1 << 6;
/// Wind element tag (`phong`).
pub const TAG_WIND: u32 = 1 << 7;
/// Light element tag (`quang`).
pub const TAG_LIGHT: u32 = 1 << 8;
/// Dark element tag (`am`).
pub const TAG_DARK: u32 = 1 << 9;
/// Chaos element tag (`hon_don`).
pub const TAG_CHAOS: u32 = 1 << 10;
/// Physical damage tag.
pub const TAG_PHYSICAL: u32 = 1 << 11;
/// Sword/saber form tag.
pub const TAG_SWORD: u32 = 1 << 12;
/// Bow form tag.
pub const TAG_BOW: u32 = 1 << 13;
/// Palm form tag.
pub const TAG_PALM: u32 = 1 << 14;
/// Talisman tag.
pub const TAG_TALISMAN: u32 = 1 << 15;
/// Formation/array tag.
pub const TAG_FORMATION: u32 = 1 << 16;
/// Pill tag.
pub const TAG_PILL: u32 = 1 << 17;
/// Quick art tag.
pub const TAG_QUICK: u32 = 1 << 18;
/// Slow/heavy art tag.
pub const TAG_SLOW: u32 = 1 << 19;
/// Buff tag.
pub const TAG_BUFF: u32 = 1 << 20;
/// Debuff tag.
pub const TAG_DEBUFF: u32 = 1 << 21;
/// Damage-over-time tag.
pub const TAG_OVER_TIME: u32 = 1 << 22;
/// Burn tag.
pub const TAG_BURN: u32 = 1 << 23;
/// Poison tag.
pub const TAG_POISON: u32 = 1 << 24;
/// Curse tag.
pub const TAG_CURSE: u32 = 1 << 25;
/// Companion/summon/creature tag.
pub const TAG_COMPANION: u32 = 1 << 26;
/// Song tag.
pub const TAG_SONG: u32 = 1 << 27;
/// Soul tag.
pub const TAG_SOUL: u32 = 1 << 28;
/// Ward/guard/shield tag.
pub const TAG_WARD: u32 = 1 << 29;
/// Heal tag.
pub const TAG_HEAL: u32 = 1 << 30;

/// Bitmask covering all 11 element tags (bits `0..=10`).
pub const ELEMENT_TAG_MASK: u32 = TAG_METAL
    | TAG_WOOD
    | TAG_WATER
    | TAG_FIRE
    | TAG_EARTH
    | TAG_ICE
    | TAG_THUNDER
    | TAG_WIND
    | TAG_LIGHT
    | TAG_DARK
    | TAG_CHAOS;

// Mechanic requirement flags for notable/small guardrails.
/// Requires companion mechanic.
pub const MECH_COMPANION: u8 = 1 << 0;
/// Requires healing mechanic.
pub const MECH_HEAL: u8 = 1 << 1;
/// Requires curse mechanic.
pub const MECH_CURSE: u8 = 1 << 2;
/// Requires status mechanic.
pub const MECH_STATUS: u8 = 1 << 3;
/// Requires ward mechanic.
pub const MECH_WARD: u8 = 1 << 4;
/// Requires reserve mechanic.
pub const MECH_RESERVE: u8 = 1 << 5;

// Notable/small stat flags for closed-stat and empty-notable checks.
/// Boosts block rating.
pub const NSTAT_BLOCK: u8 = 1 << 0;
/// Boosts evade percentage.
pub const NSTAT_EVADE: u8 = 1 << 1;
/// Boosts crit chance or crit damage.
pub const NSTAT_CRIT: u8 = 1 << 2;
/// Boosts ward stats.
pub const NSTAT_WARD: u8 = 1 << 3;
/// Boosts healing stats.
pub const NSTAT_HEAL: u8 = 1 << 4;
/// Boosts art speed.
pub const NSTAT_ART_SPEED: u8 = 1 << 5;
/// Notable with zero mods and no effect (and no qualifying cap).
pub const NSTAT_EMPTY_NOTABLE: u8 = 1 << 6;

/// Flag forbidding greedy NPC selection of a keystone.
pub const KS_NEVER_GREEDY: u8 = 1 << 0;

/// Exact 48 entries of `NativeDaoDoAllocator._KS_NEVER_GREEDY_SET`.
pub const KS_NEVER_GREEDY_SET: [&str; 48] = [
    "Boundless Sea",
    "Ever-Burning Furnace",
    "Autumn Harvest",
    "Burning Lifespan",
    "Iron Covenant",
    "Never Drawn Blood",
    "Utmost Yang",
    "Utmost Yin",
    "Immovable Mountain",
    "Steeped to Saturation",
    "Ledger of Coin and Debt",
    "Unstruck Bronze, Unending Ring",
    "Bare Rack",
    "Sun That Never Sets",
    "Spirit Garden",
    "Spiritual Aid of the Hundred Birds",
    "Fire Lotus",
    "Mountain's Weight",
    "Earthen Armour",
    "Hundred Refinements",
    "Returning Wave",
    "Ebb Tide",
    "Overheat",
    "Flowing Water",
    "Sun and Rain",
    "Ten Thousand Poisons",
    "Called Blow",
    "Unyielding Breath",
    "Petrified Heartwood",
    "Mithridatic Vessel",
    "Untaught Root Surge",
    "Gravity of the Mountain",
    "Ten Thousand Swords Return",
    "Glass Meridians",
    "Hidden Moon",
    "Keen Edge",
    "Layered Earth",
    "No Ward",
    "Open Sky",
    "Still Water",
    "Blood-Debt Petrification",
    "Earth Vein Tap",
    "Thousand Talismans",
    "Unbroken Measure",
    "Keeper of the Shard",
    "Alchemist's Heart",
    "One Sword Only",
    "Endless Road, Steady Pace",
];

/// Defensive scoped stats excluded from offensive scoped-mod dead-pick penalties.
pub const DEFENSIVE_SCOPED_STATS: [&str; 10] = [
    "resist_pct",
    "status_resist_pct",
    "damage_taken_pct",
    "evade_pct",
    "block_rating",
    "block_pct",
    "ward_resist_pct",
    "healing_taken_pct",
    "soul_res_pct",
    "timer_resist_pct",
];

/// Ward bonus stats gated behind `MECH_WARD` and `NSTAT_WARD`.
pub const WARD_BONUS_STATS: [&str; 5] = [
    "ward_bill_pct",
    "cast_ward_duration",
    "cast_ward_duration_pct",
    "ward_strength_pct",
    "ward_drain_pct",
];

/// Out-of-fight stats excluded from offensive scoped-mod dead-pick penalties.
pub const OUT_OF_FIGHT_STATS: [&str; 16] = [
    "cultivation_speed_pct",
    "lifespan_pct",
    "breakthrough_chance",
    "dan_doc_decay",
    "dan_doc_resist_pct",
    "tam_ma_resist_pct",
    "qi_deviation_pct",
    "alchemy_success",
    "refining_success",
    "herb_growth_pct",
    "mission_income_pct",
    "co_duyen_pct",
    "travel_speed_pct",
    "field_plots",
    "alchemy_yield",
    "density_bonus",
];

/// Pre-classified synergy rule for a keystone node.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct KeystoneRule {
    /// Flags (`KS_NEVER_GREEDY`).
    pub ks_flags: u8,
    /// Forbidden `PROF_*` bitmask.
    pub ks_forbid_prof: u64,
    /// Required `PROF_*` bitmask.
    pub ks_req_prof: u64,
    /// Forbidden `TAG_*` element bitmask against `art_els`.
    pub ks_forbid_el: u32,
    /// Required `TAG_*` element bitmask against `dmg_tags`.
    pub ks_req_el: u32,
    /// Required `TAG_*` bitmask against `active_tags`.
    pub ks_req_tag: u32,
}

/// Symmetrized capability incompatibility lookup matching `dao_do_allocator.h`.
#[derive(Debug, Clone)]
pub struct CapIncompatTable {
    /// Fast bitmask for capability IDs `1..=63`.
    pub mask: [u64; 64],
    /// Overflow adjacency lists for capability IDs `>= 64`.
    pub high: OrdMap<u32, Vec<u32>>,
}

impl Default for CapIncompatTable {
    fn default() -> Self {
        let mut t = Self {
            mask: [0; 64],
            high: OrdMap::new(),
        };
        t.add_edge(16, 17);
        t
    }
}

impl CapIncompatTable {
    /// Adds a symmetric incompatibility edge between capability IDs `a` and `b`.
    pub fn add_edge(&mut self, a: u32, b: u32) {
        if a == 0 || b == 0 || a == b {
            return;
        }
        if a < 64 && b < 64 {
            self.mask[a as usize] |= 1_u64 << b;
            self.mask[b as usize] |= 1_u64 << a;
            return;
        }
        push_unique(&mut self.high, a, b);
        push_unique(&mut self.high, b, a);
    }

    /// Returns `true` iff `cap_id` conflicts with any held capability.
    #[must_use]
    pub fn is_incompatible(&self, cap_id: u32, held_mask: u64, held_high: &[u32]) -> bool {
        if cap_id == 0 || (held_mask == 0 && held_high.is_empty()) {
            return false;
        }
        if cap_id < 64 && (held_mask & self.mask[cap_id as usize]) != 0 {
            return true;
        }
        if let Some(list) = self.high.get(&cap_id) {
            for &excl in list {
                if excl == cap_id {
                    continue;
                }
                if excl > 0 && excl < 64 {
                    if (held_mask & (1_u64 << excl)) != 0 {
                        return true;
                    }
                } else if held_high.contains(&excl) {
                    return true;
                }
            }
        }
        false
    }
}

fn push_unique(map: &mut OrdMap<u32, Vec<u32>>, k: u32, v: u32) {
    if let Some(list) = map.get_mut(&k) {
        if !list.contains(&v) {
            list.push(v);
        }
    } else {
        map.insert(k, vec![v]);
    }
}

/// Maps a lowercase tag/element/scope string to its canonical `TAG_*` bit (or `0`).
#[must_use]
pub fn tag_bit_of(raw: &str) -> u32 {
    match raw.trim().to_ascii_lowercase().as_str() {
        "kim" | "metal" => TAG_METAL,
        "moc" | "wood" => TAG_WOOD,
        "thuy" | "water" => TAG_WATER,
        "hoa" | "fire" => TAG_FIRE,
        "tho" | "earth" => TAG_EARTH,
        "bang" | "ice" | "cold" | "frost" => TAG_ICE,
        "loi" | "thunder" | "lightning" => TAG_THUNDER,
        "phong" | "wind" | "force" => TAG_WIND,
        "quang" | "light" => TAG_LIGHT,
        "am" | "dark" | "darkness" | "shadow" => TAG_DARK,
        "hon_don" | "chaos" => TAG_CHAOS,
        "phys" | "physical" => TAG_PHYSICAL,
        "sword" | "saber" | "sabre" => TAG_SWORD,
        "bow" => TAG_BOW,
        "palm" | "palm_strike" => TAG_PALM,
        "talisman" => TAG_TALISMAN,
        "formation" | "array" => TAG_FORMATION,
        "pill" => TAG_PILL,
        "quick" => TAG_QUICK,
        "slow" => TAG_SLOW,
        "buff" => TAG_BUFF,
        "debuff" => TAG_DEBUFF,
        "over_time" => TAG_OVER_TIME,
        "burn" => TAG_BURN,
        "poison" => TAG_POISON,
        "curse" => TAG_CURSE,
        "companion" | "summon" | "creature" => TAG_COMPANION,
        "song" => TAG_SONG,
        "soul" => TAG_SOUL,
        "ward" | "guard" | "shield" => TAG_WARD,
        "heal" => TAG_HEAL,
        _ => 0,
    }
}

/// Returns `true` iff `effect_short` belongs to [`KS_NEVER_GREEDY_SET`].
#[must_use]
pub fn is_never_greedy_keystone(effect_short: &str) -> bool {
    KS_NEVER_GREEDY_SET.contains(&effect_short)
}

/// Returns the strict synergistic allocation rule for a keystone base effect name.
#[must_use]
pub fn classify_keystone(effect_short: &str) -> KeystoneRule {
    if is_never_greedy_keystone(effect_short) {
        return KeystoneRule {
            ks_flags: KS_NEVER_GREEDY,
            ..KeystoneRule::default()
        };
    }
    match effect_short {
        "Nirvana" => KeystoneRule {
            ks_forbid_prof: PROF_HAS_HEAL | PROF_CLOSED_HEAL,
            ..KeystoneRule::default()
        },
        "Heaven's Eye" => KeystoneRule {
            ks_forbid_prof: PROF_HAS_WARD | PROF_CLOSED_CRIT,
            ks_req_prof: PROF_KS_HAS_EXPOSED,
            ..KeystoneRule::default()
        },
        "Fire Feeds Fire" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_BURN,
            ks_req_el: TAG_FIRE,
            ks_forbid_el: TAG_WATER,
            ..KeystoneRule::default()
        },
        "Frost Seal" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_ICE,
            ks_forbid_el: TAG_FIRE,
            ..KeystoneRule::default()
        },
        "Ageless Pine" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_WOOD_BUFF,
            ..KeystoneRule::default()
        },
        "Strangling Vines" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_WOOD_DEBUFF,
            ..KeystoneRule::default()
        },
        "Water Begets Wood" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_WATER_BUFF,
            ks_req_el: TAG_WATER | TAG_WOOD,
            ks_forbid_el: TAG_EARTH,
            ..KeystoneRule::default()
        },
        "Wood Begets Fire" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_WOOD_BUFF,
            ks_req_el: TAG_WOOD | TAG_FIRE,
            ks_forbid_el: TAG_METAL,
            ..KeystoneRule::default()
        },
        "Metal Begets Water" => KeystoneRule {
            ks_req_el: TAG_METAL | TAG_WATER,
            ks_forbid_el: TAG_WOOD,
            ..KeystoneRule::default()
        },
        "Rising Tide" => KeystoneRule {
            ks_req_prof: PROF_KS_HAS_WATER_STACK,
            ks_req_el: TAG_WATER,
            ..KeystoneRule::default()
        },
        _ => KeystoneRule {
            ks_flags: KS_NEVER_GREEDY,
            ..KeystoneRule::default()
        },
    }
}
