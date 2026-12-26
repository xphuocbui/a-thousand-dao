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

#[path = "records_entities_person_aux.rs"]
mod person_aux;
pub use person_aux::{
    BtFateRecord, CopingTraitRecord, DiagramSlotRecord, GainedTraitRecord, ItemAbilityEntry,
    ItemBonusEntry, NpcTraitsRecord, PersonBondRecord, PersonDiagramRecord, PersonTechDefRecord,
    PersonTechRecord, SkillEntryRecord, TalentTraitRecord, ThienPhuRecord, TieRowRecord,
};

/// Complete persisted record for a cultivator/NPC/beast (`176` non-currency census fields + `extras`).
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
    // WIRE-ORDER FROZEN: keep `extras` at slot 167 before slots 168..=176 to match
    // `save_sparse_people.rs` and legacy 168-slot Tag-2 positional `rmp_serde` saves.
    /// Extension map for rare/polymorphic keys absent from the core census (slot 167).
    #[serde(default)]
    pub extras: OrdMap<String, Value>,
    /// Conditional v1 player great-project access toggles (slot 168).
    #[serde(default)]
    pub gp_access_toggles: Option<Value>,
    /// Conditional v1 player bonus mastery points (slot 169).
    #[serde(default)]
    pub bonus_mastery_points: Option<i64>,
    /// Conditional v1 player avatar Way ID (slot 170).
    #[serde(default)]
    pub avatar_way_id: Option<String>,
    /// Conditional v1 player combat prep choice presets (slot 171).
    #[serde(default)]
    pub prep_choice_presets: Option<Value>,
    /// Conditional v1 player stored jade art slug (slot 172).
    #[serde(default)]
    pub stored_jade_art: Option<String>,
    /// Conditional v1 player secret-inheritance chosen tag (slot 173).
    #[serde(default)]
    pub si_chosen_tag: Option<String>,
    /// Conditional v1 former sect ID (slot 174).
    #[serde(default)]
    pub former_sect_id: Option<String>,
    /// Conditional v1 dead-legend milestone: founded a clan (slot 175).
    #[serde(default)]
    pub milestone_founded_clan: Option<bool>,
    /// Conditional v1 dead-legend signature forged item name (slot 176).
    #[serde(default)]
    pub signature_forged_item_name: Option<String>,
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
                        if rest.is_empty() || !rest.len().is_multiple_of(2) {
                            return Err(E::custom("truncated or empty u16 tree_nodes blob"));
                        }
                        let mut out = Vec::with_capacity(rest.len() / 2);
                        for &chunk in rest.as_chunks::<2>().0 {
                            out.push(u32::from(u16::from_le_bytes(chunk)));
                        }
                        Ok(out)
                    }
                    1 => {
                        if rest.is_empty() || !rest.len().is_multiple_of(4) {
                            return Err(E::custom("truncated or empty u32 tree_nodes blob"));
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
