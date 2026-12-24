//! Persisted entity records for `people`, `items`, and `sects` from `state_census.json`.
//!
//! Currency invariants (compile-time enforced):
//! - [`PersonRecord`] intentionally has **NO `linh_thach` field**.
//! - [`SectRecord`] intentionally has **NO `treasury` field**.
//!
//! All Linh Thach balances live exclusively inside `sim_state::MoneyLedger`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId};

#[path = "records_entities_item_sect.rs"]
mod item_sect;
pub use item_sect::{ItemRecord, SectRecord};

/// Typed companion/beast bond descriptor replacing `Option<Value>` on `PersonRecord::bond`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonBondRecord {
    /// Keeper slug when bonded as a kept creature.
    pub keeper: Option<String>,
    /// Rider slug when bonded as a mount.
    pub rider: Option<String>,
    /// Year bonded.
    pub since: f64,
    /// Optional event ID.
    pub event: Option<String>,
    /// Human-readable bond rule text.
    pub rule: String,
}

/// Typed breakthrough fate entry replacing `Option<Value>` on `PersonRecord::bt_fate`.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct BtFateRecord {
    /// Target realm index.
    pub realm: Option<i64>,
    /// Whether the fated breakthrough succeeds.
    pub ok: Option<bool>,
}

/// Typed craft skill progress entry replacing nested `Value` objects in `PersonRecord::skills`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SkillEntryRecord {
    /// Current skill level.
    pub level: i64,
    /// Accumulated skill XP.
    pub xp: f64,
}

/// Typed item ability unlock entry replacing `Option<Value>` on `ItemRecord::abilities`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemAbilityEntry {
    /// Ability identifier.
    pub ability_id: String,
    /// Layer at which this ability unlocks.
    pub unlock_layer: f64,
}

/// Typed item stat bonus entry replacing `Option<Value>` on `ItemRecord::bonuses`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemBonusEntry {
    /// Stat key.
    pub stat: String,
    /// Numeric bonus value.
    pub value: f64,
}

/// Typed `PersonRecord::thien_phu` innate talent scores (zero `serde_json::Value` overhead).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ThienPhuRecord {
    /// Comprehension (`ngo_tinh`).
    pub ngo_tinh: f64,
    /// Physique (`can_cot`).
    pub can_cot: f64,
    /// Soul (`than_hon`).
    pub than_hon: f64,
    /// Luck (`khi_van`).
    pub khi_van: f64,
    /// Dao heart (`dao_tam`).
    pub dao_tam: f64,
    /// Charm (`mi_luc`).
    pub mi_luc: f64,
    /// Willpower (`nghi_luc`, used by worldgen/builders).
    pub nghi_luc: f64,
}

impl ThienPhuRecord {
    /// Looks up a talent score by canonical slug.
    #[must_use]
    pub fn get(&self, id: &str) -> Option<f64> {
        match id {
            "ngo_tinh" => Some(self.ngo_tinh),
            "can_cot" => Some(self.can_cot),
            "than_hon" => Some(self.than_hon),
            "khi_van" => Some(self.khi_van),
            "dao_tam" => Some(self.dao_tam),
            "mi_luc" => Some(self.mi_luc),
            "nghi_luc" => Some(self.nghi_luc),
            _ => None,
        }
    }
}

/// Typed gained trait entry inside [`NpcTraitsRecord`].
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct GainedTraitRecord {
    /// Trait slug.
    pub id: String,
    /// Expiry season (`-1` if permanent).
    pub expires: i64,
    /// Optional target ID.
    pub target: String,
    /// Whether authored by story/script.
    pub authored: bool,
}

/// Typed talent trait entry inside [`NpcTraitsRecord`].
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct TalentTraitRecord {
    /// Trait slug.
    pub id: String,
    /// Trait tier index.
    pub tier: i64,
}

/// Typed coping trait entry inside [`NpcTraitsRecord`].
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct CopingTraitRecord {
    /// Coping trait slug.
    pub id: String,
    /// Expiry season.
    pub expires: i64,
    /// Refresh counter.
    pub refreshes: i64,
    /// Hardened flag.
    pub hardened: bool,
}

/// Typed `PersonRecord::npc_traits` record (eliminates ~90k `serde_json::Value` allocations).
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct NpcTraitsRecord {
    /// Personality trait slugs.
    pub personality: Vec<String>,
    /// Calling slug.
    pub calling: Option<String>,
    /// Upbringing slug.
    pub upbringing: Option<String>,
    /// Lifestyle slug.
    pub lifestyle: Option<String>,
    /// Fate trait slugs.
    pub fate: Vec<String>,
    /// Path trait slugs.
    pub path: Vec<String>,
    /// Health trait slugs.
    pub health: Vec<String>,
    /// Dynamic gained traits.
    pub gained: Vec<GainedTraitRecord>,
    /// Innate talent traits.
    pub talent: Vec<TalentTraitRecord>,
    /// Active coping trait.
    pub coping: Option<CopingTraitRecord>,
}

/// Typed `PersonRecord::tie_rows` modifier entry.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct TieRowRecord {
    /// Stat slug.
    pub stat: String,
    /// Numeric modifier value.
    pub value: f64,
    /// Source category (`"dao_lu"`, `"master"`, etc.).
    pub source: String,
    /// Counterparty person ID string.
    pub with: String,
}

/// Typed technique definition stored inside [`PersonTechRecord`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonTechDefRecord {
    /// Technique identifier.
    pub tech_id: String,
    /// Display name.
    pub name: String,
    /// Tier index.
    pub tier: i64,
    /// Tier display name.
    pub tier_name: String,
    /// Technique kind (`"main"`, `"aux"`, `"body"`, `"secret"`).
    pub tech_kind: String,
    /// Total layer count.
    pub layers: i64,
    /// Element/variant tags.
    pub names: Vec<String>,
    /// Origin token.
    pub origin: String,
    /// Lineage adaptation bypass flag.
    pub adapted_copy: bool,
    /// Unlocked abilities.
    pub abilities: Vec<ItemAbilityEntry>,
    /// Raw stat bonuses.
    pub bonuses: Vec<ItemBonusEntry>,
    /// Optional technique effect dicts.
    pub effects: Vec<Value>,
    /// Optional passive descriptors.
    pub passives: Option<Vec<Value>>,
    /// Seal clusters.
    pub seal_clusters: Vec<Value>,
}

/// Typed formation diagram slot entry inside [`PersonDiagramRecord`].
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct DiagramSlotRecord {
    /// Slotted combat art ID.
    pub art_id: Option<String>,
    /// Optional trigger condition token.
    pub condition: Option<String>,
}

/// Typed `PersonRecord::diagram` / preset record (eliminates ~36k `serde_json::Value` allocations).
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonDiagramRecord {
    /// Diagram slug (`"luc_hop"`, `"luong_nghi"`, etc.).
    pub id: String,
    /// Optional explicit `diagram_id` set by formation actions.
    pub diagram_id: Option<String>,
    /// Diagram grade/level.
    pub level: i64,
    /// Placed combat art slugs.
    pub placement: Vec<String>,
    /// Whether formation is laid.
    pub lay: bool,
    /// Optional lay mode (`"auto"`, `"always"`, `"save"`).
    pub lay_mode: Option<String>,
    /// Optional offensive prep talisman slug.
    pub offense_talisman: Option<String>,
    /// Optional defensive prep talisman slug.
    pub defense_talisman: Option<String>,
    /// Configured slot overrides.
    pub slots: Vec<DiagramSlotRecord>,
}

/// Typed entry in `PersonRecord::techniques` (eliminates ~150k `BTreeMap` allocations).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonTechRecord {
    /// Optional short ID set by newly learned stubs.
    pub id: Option<String>,
    /// Optional level set by newly learned stubs.
    pub level: Option<i64>,
    /// Optional source tag set by newly learned stubs.
    pub source: Option<String>,
    /// Hydrated technique definition (shared across `Arc` clones when decoded from `TTD2` v1 tag 3).
    #[serde(default, with = "arc_opt_serde")]
    pub def: Option<std::sync::Arc<PersonTechDefRecord>>,
    /// Mastered layer index.
    pub layer: Option<i64>,
    /// Mastery fraction.
    pub mastery: Option<f64>,
    /// Sealing seasons remaining.
    pub seal_seasons: Option<i64>,
    /// Lineage adaptation bypass flag.
    pub adapted_copy: Option<bool>,
}

mod arc_opt_serde {
    use std::sync::Arc;

    use serde::{Deserialize, Deserializer, Serialize, Serializer};

    pub fn serialize<T: Serialize, S: Serializer>(
        val: &Option<Arc<T>>,
        serializer: S,
    ) -> Result<S::Ok, S::Error> {
        match val {
            Some(arc) => serializer.serialize_some(&**arc),
            None => serializer.serialize_none(),
        }
    }

    pub fn deserialize<'de, T: Deserialize<'de>, D: Deserializer<'de>>(
        deserializer: D,
    ) -> Result<Option<Arc<T>>, D::Error> {
        Option::<T>::deserialize(deserializer).map(|opt| opt.map(Arc::new))
    }
}

/// Complete persisted record for a cultivator/NPC/beast (`164` non-currency census fields).
///
/// `linh_thach` is deliberately absent so an unbooked purse write cannot compile.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonRecord {
    /// Canonical person ID (e.g., `"p1"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Optional epithet/nickname.
    pub nickname: Option<String>,
    /// Gender token (`"male"`, `"female"`, etc.).
    pub gender: Option<String>,
    /// Living status (mirrored in `WorldDb`'s private `living` index).
    pub alive: bool,
    /// True for the active player character.
    pub is_player: bool,
    /// True for spirit beasts.
    pub is_beast: bool,
    /// Current age in years.
    pub age: f64,
    /// Marked aged/elderly.
    pub aged_old: bool,
    /// Birth year.
    pub born_year: Option<i64>,
    /// Death year.
    pub death_year: Option<i64>,
    /// Cause of death string.
    pub death_cause: Option<String>,
    /// Creation source (`"worldgen"`, etc.).
    pub created_by: Option<String>,
    /// Visual age band token.
    pub visual_age_band: Option<String>,
    /// Origin slug.
    pub origin: Option<String>,
    /// Archetype slug.
    pub archetype: Option<String>,
    /// Birth mode token.
    pub birth_mode: Option<String>,
    /// Role token.
    pub role: Option<String>,
    /// Beast species slug.
    pub species: Option<String>,
    /// Portrait asset path.
    pub portrait_path: Option<String>,
    /// Cast roster key (if authored cast).
    pub cast_key: Option<String>,
    /// Authored rank slug.
    pub authored_rank: Option<String>,
    /// Build source tag.
    pub build_source: Option<String>,
    /// Background string/object.
    pub background: Option<Value>,
    /// Canonical dao slug.
    pub canonical_dao: Option<String>,
    /// Scripted dao override.
    pub scripted_dao: Option<Value>,
    /// Dao facet slug.
    pub dao_facet: Option<String>,
    /// Dao lineage ID.
    pub dao_lineage_id: Option<String>,
    /// Su mon lineage ID.
    pub su_mon_lineage_id: Option<String>,
    /// Current sect ID string (managed via `WorldDb::set_person_sect`).
    pub sect_id: Option<String>,
    /// Current sect rank token.
    pub sect_rank: Option<String>,
    /// Last sect ID string.
    pub last_sect_id: Option<String>,
    /// Last sect rank token.
    pub last_sect_rank: Option<String>,
    /// Whether this person ever joined a sect.
    pub ever_joined_sect: Option<bool>,
    /// Joined season index.
    pub joined_season: Option<i64>,
    /// Joined year.
    pub joined_year: Option<i64>,
    /// Clan ID string (managed via `WorldDb::set_person_clan`).
    pub clan_id: Option<String>,
    /// Family ID string.
    pub family_id: Option<String>,
    /// Current place ID string (managed via `WorldDb::set_person_location`).
    pub location_id: Option<String>,
    /// Home place ID string.
    pub home_id: Option<String>,
    /// Birthplace ID string.
    pub birthplace: Option<String>,
    /// Owning master/owner ID (for beasts/servants).
    pub owner_id: Option<String>,
    /// Parent person ID.
    pub parent_id: Option<String>,
    /// Co-parent person ID.
    pub co_parent_id: Option<String>,
    /// Master person ID.
    pub master_id: Option<String>,
    /// Spouse person ID.
    pub spouse_id: Option<String>,
    /// Marital status token.
    pub marital_status: Option<String>,
    /// Whether open to romance.
    pub romance_open: Option<bool>,
    /// Late spouse name/record.
    pub late_spouse: Option<Value>,
    /// Late dao lu name/record.
    pub late_dao_lu: Option<Value>,
    /// Past spouses list.
    pub past_spouses: Vec<Value>,
    /// Past su-do records.
    pub past_su_do: Vec<Value>,
    /// Leaders served under.
    pub served_under: Option<String>,
    /// Realm index (`0..=4`).
    pub realm_index: i64,
    /// Stage inside realm (`0..=3`).
    pub stage: i64,
    /// Level.
    pub level: i64,
    /// Peak level achieved.
    pub level_peak: i64,
    /// Current cultivation XP (`tu_vi`).
    pub tu_vi: f64,
    /// Cultivation root descriptor.
    pub root: Option<Value>,
    /// Spirit root (`linh_can`).
    pub linh_can: Option<Value>,
    /// Natural talents (`thien_phu`).
    pub thien_phu: Option<ThienPhuRecord>,
    /// Power estimate.
    pub power: Option<f64>,
    /// Vitality fraction.
    pub vitality: f64,
    /// Pill toxin (`dan_doc`).
    pub dan_doc: f64,
    /// Heart demon (`tam_ma`).
    pub tam_ma: f64,
    /// Lifespan bonus years.
    pub lifespan_bonus: f64,
    /// Loyalty rating.
    pub loyalty: Option<f64>,
    /// Bond descriptor/score.
    pub bond: Option<PersonBondRecord>,
    /// Years bonded.
    pub bond_years: Option<f64>,
    /// Attitude value/dict.
    pub attitude: Option<Value>,
    /// Province modifier float (note: NOT a province ID in Godot data!).
    pub prov: Option<f64>,
    /// Stone boost modifier.
    pub stone_boost: Option<f64>,
    /// Breakthrough insight flag.
    pub has_insight: Option<bool>,
    /// Advance insight percentage points.
    pub advance_insight_pp: Option<f64>,
    /// Edge flag.
    pub has_edge: Option<bool>,
    /// Breakthrough fate descriptor.
    pub bt_fate: Option<BtFateRecord>,
    /// Bare breakthrough attempts count.
    pub bare_attempts: i64,
    /// Failed pills count.
    pub failed_pills: i64,
    /// Heart demon used count/bool.
    pub heart_demon_used: Option<Value>,
    /// Talisman used flag.
    pub talisman_used: Option<bool>,
    /// Hoa Than root tier.
    pub hoa_than_root_tier: Option<i64>,
    /// Sun dao tam realm gained.
    pub sun_dao_tam_realm_gained: Option<Value>,
    /// Season time used.
    pub season_time_used: Option<f64>,
    /// Injured seasons remaining.
    pub injured_seasons: Option<i64>,
    /// Injured this season flag.
    pub injured_this_season: Option<bool>,
    /// Hatched flag (beasts).
    pub hatched: Option<bool>,
    /// Hatched this season flag.
    pub hatched_this_season: Option<bool>,
    /// Active in combat flag.
    pub active_in_combat: Option<bool>,
    /// Natal beast/item flag.
    pub is_natal: Option<bool>,
    /// Natal item ID.
    pub natal_item_id: Option<String>,
    /// Natal anchor season.
    pub natal_anchor_season: Option<i64>,
    /// Natal base seasons.
    pub natal_base_seasons: Option<i64>,
    /// Natal paused flag.
    pub natal_paused: Option<bool>,
    /// Natal seasons accumulated.
    pub natal_seasons: Option<f64>,
    /// Sealing exhaustion seasons remaining.
    pub sealing_exhaustion_seasons: i64,
    /// Active sealing job descriptor.
    pub sealing_job: Option<Value>,
    /// Abode grade.
    pub abode_grade: Option<i64>,
    /// Abode slot index.
    pub abode_slot: Option<Value>,
    /// Abode unpaid seasons.
    pub abode_unpaid: Option<i64>,
    /// Last feud year.
    pub last_feud_year: Option<i64>,
    /// Last talk season.
    pub last_talk_season: Option<i64>,
    /// Last trait shift season.
    pub last_trait_shift_season: Option<i64>,
    /// Blink year.
    pub blink_year: Option<i64>,
    /// Met player flag.
    pub met_player: Option<bool>,
    /// Visited flag/list.
    pub visited: Option<Value>,
    /// Cast compacted stub flag.
    pub cast_compacted: Option<bool>,
    /// Dead NPC compacted stub flag.
    pub compacted: Option<bool>,
    /// Dead-legend ledger/bio milestone marker.
    pub has_ledger_or_biography_milestone: Option<bool>,
    /// Tree baseline version string.
    pub tree_baseline: Option<String>,
    /// Available tree points.
    pub tree_points: Option<i64>,
    /// Quest tree points used.
    pub quest_tree_points_used: Option<i64>,
    /// Quest gain total weight.
    pub quest_gain_total_w: Option<f64>,
    /// Way glimpses used map/count.
    pub way_glimpses_used: Option<Value>,
    /// Great project raw stamina used map/value.
    pub gp_st_raw_used: Option<Value>,
    /// Great project stamina season.
    pub gp_st_season: Option<i64>,
    /// Estate snapshot at death.
    pub estate_at_death: Option<Value>,
    /// Main technique ID.
    pub main_tech: Option<String>,
    /// Second technique ID.
    pub second_tech: Option<String>,
    /// Auxiliary technique IDs.
    pub aux_tech: Vec<String>,
    /// Combat state/cache.
    pub combat: Option<Value>,
    /// Active diagram loadout.
    pub diagram: Option<PersonDiagramRecord>,
    /// Foreseen ambush preset.
    pub diagram_preset_foreseen: Option<PersonDiagramRecord>,
    /// Ambush preset.
    pub diagram_preset_ambush: Option<PersonDiagramRecord>,
    /// Equipped items map.
    pub equipped: Option<Value>,
    /// Equipment slots descriptor.
    pub equip_slots: Option<OrdMap<String, String>>,
    /// Slotted talismans.
    pub slotted_talismans: Option<Value>,
    /// Slotted phu bao.
    pub slotted_phu_bao: Option<Value>,
    /// Talisman pouch.
    pub talisman_pouch: Option<Value>,
    /// Technique map keyed by tech ID (hydrated!).
    pub techniques: OrdMap<String, PersonTechRecord>,
    /// Legacy observer watch flag persisted on watched NPCs.
    pub observer_watched: Option<bool>,
    /// Legacy sect desertion flag persisted on deserted NPCs.
    pub deserted: Option<bool>,
    /// Unlocked Dao Do tree nodes (hydrated from base64 u16 LE; byte-packed on binary wire).
    #[serde(with = "tree_nodes_wire")]
    pub tree_nodes: Vec<u32>,
    /// Open Way nodes.
    pub way_nodes_open: Option<Value>,
    /// Unlocked Ways.
    pub ways_unlocked: Option<Value>,
    /// Side tree ranks.
    pub side_tree_ranks: Option<Value>,
    /// Dao Do masteries.
    pub dao_do_masteries: Option<Value>,
    /// Learned skills.
    pub skills: Option<OrdMap<String, SkillEntryRecord>>,
    /// Unlocked capabilities.
    pub capabilities: Option<Value>,
    /// NPC traits dictionary.
    pub npc_traits: Option<NpcTraitsRecord>,
    /// Legacy traits array.
    pub traits: Vec<Value>,
    /// Perks list.
    pub perks: Vec<Value>,
    /// Tags list.
    pub tags: Vec<Value>,
    /// Owned beasts list.
    pub beasts: Vec<Value>,
    /// Insect colonies list/map.
    pub insect_colonies: Option<Value>,
    /// Formations list/map.
    pub formations: Option<Value>,
    /// Known blueprints.
    pub known_blueprints: Vec<Value>,
    /// Known diagrams.
    pub known_diagrams: Vec<Value>,
    /// Known talisman patterns.
    pub known_talisman_patterns: Vec<Value>,
    /// Breakthrough ages map.
    pub breakthrough_ages: Option<Value>,
    /// Breakthrough attempt log.
    pub attempt_log: Vec<Value>,
    /// Pill usage map.
    pub pill_uses: Option<Value>,
    /// Active cap usage map.
    pub cap_used: Option<Value>,
    /// Fight meters map.
    pub fight_meters: Option<Value>,
    /// Active visits list/map.
    pub active_visits: Option<Value>,
    /// Met person IDs list.
    pub met_list: Vec<Value>,
    /// Tie row IDs cached on person.
    pub tie_rows: Vec<TieRowRecord>,
    /// Interaction buffs.
    pub interaction_buffs: Option<Value>,
    /// Interaction flags.
    pub interaction_flags: Option<Value>,
    /// Tribulation buffs.
    pub tribulation_buffs: Option<Value>,
    /// Quest boons.
    pub quest_boons: Option<Value>,
    /// Player milestones.
    pub player_milestones: Option<Value>,
    /// Wants / ambitions list/map.
    pub wants: Option<Value>,
    /// Primary secret.
    pub secret: Option<Value>,
    /// Secrets collection.
    pub secrets: Option<Value>,
    /// Agent state dictionary.
    pub agent: Option<Value>,
    /// Compacted memories (hydrated!).
    pub memories: Vec<Value>,
    /// Compacted life ledger (hydrated!).
    pub life_ledger: Vec<Value>,
    /// Extension map for rare/polymorphic keys absent from the core census.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

impl PersonRecord {
    /// Parses [`Self::sect_id`] into a typed [`SectId`] when non-empty.
    #[must_use]
    pub fn parsed_sect_id(&self) -> Option<SectId> {
        self.sect_id.as_deref().and_then(|s| s.parse().ok())
    }

    /// Parses [`Self::id`] into a typed [`PersonId`].
    #[must_use]
    pub fn parsed_id(&self) -> Option<PersonId> {
        self.id.parse().ok()
    }
}

/// Compact little-endian byte-blob codec for `PersonRecord::tree_nodes` on binary wires
/// while still decoding JSON arrays seamlessly during Godot save import.
mod tree_nodes_wire {
    use serde::{Deserializer, Serializer, de};

    pub fn serialize<S: Serializer>(nodes: &[u32], serializer: S) -> Result<S::Ok, S::Error> {
        if !serializer.is_human_readable() {
            if nodes.is_empty() {
                return serializer.serialize_bytes(&[]);
            }
            let fits_u16 = nodes.iter().all(|&n| n <= u32::from(u16::MAX));
            let buf = if fits_u16 {
                let mut b = Vec::with_capacity(1 + nodes.len() * 2);
                b.push(0);
                for &n in nodes {
                    b.extend_from_slice(&(n as u16).to_le_bytes());
                }
                b
            } else {
                let mut b = Vec::with_capacity(1 + nodes.len() * 4);
                b.push(1);
                for &n in nodes {
                    b.extend_from_slice(&n.to_le_bytes());
                }
                b
            };
            return serializer.serialize_bytes(&buf);
        }
        serializer.collect_seq(nodes.iter().copied())
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(deserializer: D) -> Result<Vec<u32>, D::Error> {
        struct NodesVisitor;
        impl<'de> de::Visitor<'de> for NodesVisitor {
            type Value = Vec<u32>;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("packed tree_nodes bytes or u32 array")
            }
            fn visit_bytes<E: de::Error>(self, v: &[u8]) -> Result<Vec<u32>, E> {
                let Some((&tag, rest)) = v.split_first() else {
                    return Ok(Vec::new());
                };
                match tag {
                    0 => {
                        if !rest.len().is_multiple_of(2) {
                            return Err(E::custom("truncated u16 tree_nodes blob"));
                        }
                        let mut out = Vec::with_capacity(rest.len() / 2);
                        for &chunk in rest.as_chunks::<2>().0 {
                            out.push(u32::from(u16::from_le_bytes(chunk)));
                        }
                        Ok(out)
                    }
                    1 => {
                        if !rest.len().is_multiple_of(4) {
                            return Err(E::custom("truncated u32 tree_nodes blob"));
                        }
                        let mut out = Vec::with_capacity(rest.len() / 4);
                        for &chunk in rest.as_chunks::<4>().0 {
                            out.push(u32::from_le_bytes(chunk));
                        }
                        Ok(out)
                    }
                    other => Err(E::custom(format!("unknown tree_nodes tag {other}"))),
                }
            }
            fn visit_seq<A: de::SeqAccess<'de>>(self, mut seq: A) -> Result<Vec<u32>, A::Error> {
                let mut out = Vec::with_capacity(seq.size_hint().unwrap_or(0).min(4096));
                while let Some(v) = seq.next_element::<u32>()? {
                    out.push(v);
                }
                Ok(out)
            }
        }
        if deserializer.is_human_readable() {
            deserializer.deserialize_seq(NodesVisitor)
        } else {
            deserializer.deserialize_bytes(NodesVisitor)
        }
    }
}
