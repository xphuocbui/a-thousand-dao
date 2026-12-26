//! Auxiliary typed sub-records embedded in [`PersonRecord`] and [`ItemRecord`].

use serde::{Deserialize, Serialize};
use serde_json::Value;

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
    /// Whether the fate was authored rather than rolled. Keep this field last: it is left out
    /// when absent so records without it encode exactly as before.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub authored: Option<bool>,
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
