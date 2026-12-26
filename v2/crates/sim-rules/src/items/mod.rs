//! Pure item stat extraction, slot legality, and equipment set bonuses.

pub mod sets;
pub mod slots;
pub mod stats;

pub use sets::{SetBonusLine, active_bonuses, active_mod_sources, has_any_set_piece};
pub use slots as equip_slots;
pub use slots::{
    ControlOptions, ControlResult, EXTRA_SLOT, EquipConfig, LinearControlOptions,
    can_equip_in_slot, controlled, controlled_linear, extract_equipped_ids,
};
pub use stats::{ARTIFACT_LOCAL_STATS, ItemStatLine, all_lines, is_artifact_local, lines, total};
