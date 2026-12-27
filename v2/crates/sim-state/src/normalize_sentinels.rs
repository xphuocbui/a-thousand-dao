//! Canonical empty-string sentinel normalization for [`WorldDb`] (`IC-W17-M1-01`).
//!
//! Legacy Godot v1 saves encode unset optional references as `""` instead of `null`/omitted.
//! Calling [`normalize_world_empty_sentinels`] during Godot JSON import and `TTD2` decode
//! converts `Some("")` and nullable-ID `Some(Value::String(""))` sentinels to `None` while
//! leaving all non-optional `String` fields untouched.

use serde_json::Value;
use sim_data::{
    EventRecord, GreatProjectRecord, ItemRecord, PersonDiagramRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RatingRecord, RegionRecord, SectRecord, TieRecord,
};

use crate::world_db::WorldDb;

#[inline]
fn clear_empty_opt_str(slot: &mut Option<String>) {
    if slot.as_deref().is_some_and(str::is_empty) {
        *slot = None;
    }
}

#[inline]
fn clear_empty_opt_val(slot: &mut Option<Value>) {
    if slot
        .as_ref()
        .and_then(Value::as_str)
        .is_some_and(str::is_empty)
    {
        *slot = None;
    }
}

fn normalize_diagram(diagram: &mut PersonDiagramRecord) {
    clear_empty_opt_str(&mut diagram.diagram_id);
    clear_empty_opt_str(&mut diagram.lay_mode);
    clear_empty_opt_str(&mut diagram.offense_talisman);
    clear_empty_opt_str(&mut diagram.defense_talisman);
    for slot in &mut diagram.slots {
        clear_empty_opt_str(&mut slot.art_id);
        clear_empty_opt_str(&mut slot.condition);
    }
}

fn normalize_person(p: &mut PersonRecord) {
    clear_empty_opt_str(&mut p.nickname);
    clear_empty_opt_str(&mut p.gender);
    clear_empty_opt_str(&mut p.death_cause);
    clear_empty_opt_str(&mut p.created_by);
    clear_empty_opt_str(&mut p.visual_age_band);
    clear_empty_opt_str(&mut p.origin);
    clear_empty_opt_str(&mut p.archetype);
    clear_empty_opt_str(&mut p.birth_mode);
    clear_empty_opt_str(&mut p.role);
    clear_empty_opt_str(&mut p.species);
    clear_empty_opt_str(&mut p.portrait_path);
    clear_empty_opt_str(&mut p.cast_key);
    clear_empty_opt_str(&mut p.authored_rank);
    clear_empty_opt_str(&mut p.build_source);
    clear_empty_opt_str(&mut p.canonical_dao);
    clear_empty_opt_str(&mut p.dao_facet);
    clear_empty_opt_str(&mut p.dao_lineage_id);
    clear_empty_opt_str(&mut p.su_mon_lineage_id);
    clear_empty_opt_str(&mut p.sect_id);
    clear_empty_opt_str(&mut p.sect_rank);
    clear_empty_opt_str(&mut p.last_sect_id);
    clear_empty_opt_str(&mut p.last_sect_rank);
    clear_empty_opt_str(&mut p.clan_id);
    clear_empty_opt_str(&mut p.family_id);
    clear_empty_opt_str(&mut p.location_id);
    clear_empty_opt_str(&mut p.home_id);
    clear_empty_opt_str(&mut p.birthplace);
    clear_empty_opt_str(&mut p.owner_id);
    clear_empty_opt_str(&mut p.parent_id);
    clear_empty_opt_str(&mut p.co_parent_id);
    clear_empty_opt_str(&mut p.master_id);
    clear_empty_opt_str(&mut p.spouse_id);
    clear_empty_opt_str(&mut p.marital_status);
    clear_empty_opt_str(&mut p.served_under);
    clear_empty_opt_str(&mut p.natal_item_id);
    clear_empty_opt_str(&mut p.tree_baseline);
    clear_empty_opt_str(&mut p.main_tech);
    clear_empty_opt_str(&mut p.second_tech);
    clear_empty_opt_str(&mut p.avatar_way_id);
    clear_empty_opt_str(&mut p.stored_jade_art);
    clear_empty_opt_str(&mut p.si_chosen_tag);
    clear_empty_opt_str(&mut p.former_sect_id);
    clear_empty_opt_str(&mut p.signature_forged_item_name);

    clear_empty_opt_val(&mut p.late_spouse);
    clear_empty_opt_val(&mut p.late_dao_lu);
    clear_empty_opt_val(&mut p.background);

    if let Some(bond) = p.bond.as_mut() {
        clear_empty_opt_str(&mut bond.keeper);
        clear_empty_opt_str(&mut bond.rider);
        clear_empty_opt_str(&mut bond.event);
    }
    if let Some(traits) = p.npc_traits.as_mut() {
        clear_empty_opt_str(&mut traits.calling);
        clear_empty_opt_str(&mut traits.upbringing);
        clear_empty_opt_str(&mut traits.lifestyle);
    }
    if let Some(d) = p.diagram.as_mut() {
        normalize_diagram(d);
    }
    if let Some(d) = p.diagram_preset_foreseen.as_mut() {
        normalize_diagram(d);
    }
    if let Some(d) = p.diagram_preset_ambush.as_mut() {
        normalize_diagram(d);
    }
    for (_, tech) in p.techniques.iter_mut() {
        clear_empty_opt_str(&mut tech.id);
        clear_empty_opt_str(&mut tech.source);
    }
}

fn normalize_item(it: &mut ItemRecord) {
    clear_empty_opt_str(&mut it.owner_id);
    clear_empty_opt_str(&mut it.kind);
    clear_empty_opt_str(&mut it.name);
    clear_empty_opt_str(&mut it.name_en);
    clear_empty_opt_str(&mut it.name_vi);
    clear_empty_opt_str(&mut it.name_key);
    clear_empty_opt_str(&mut it.element);
    clear_empty_opt_str(&mut it.base);
    clear_empty_opt_str(&mut it.template_id);
    clear_empty_opt_str(&mut it.tech_id);
    clear_empty_opt_str(&mut it.tech_kind);
    clear_empty_opt_str(&mut it.diagram_id);
    clear_empty_opt_str(&mut it.family_id);
    clear_empty_opt_str(&mut it.species);
    clear_empty_opt_str(&mut it.species_id);
    clear_empty_opt_str(&mut it.maker_id);
    clear_empty_opt_str(&mut it.consignor_id);
    clear_empty_opt_str(&mut it.consigned_auction_id);
    clear_empty_opt_str(&mut it.origin_market);
    clear_empty_opt_str(&mut it.par_key);
    clear_empty_opt_str(&mut it.tier_name);
    clear_empty_opt_str(&mut it.sealed_art_id);
    clear_empty_opt_str(&mut it.sealed_element);
    clear_empty_opt_str(&mut it.named);
}

fn normalize_place(pl: &mut PlaceRecord) {
    clear_empty_opt_str(&mut pl.name_han);
    clear_empty_opt_str(&mut pl.former_name);
    clear_empty_opt_str(&mut pl.gloss);
    clear_empty_opt_str(&mut pl.place_type);
    clear_empty_opt_str(&mut pl.kind);
    clear_empty_opt_str(&mut pl.region_id);
    clear_empty_opt_str(&mut pl.province_id);
    clear_empty_opt_str(&mut pl.sect_id);
    clear_empty_opt_str(&mut pl.famous_site_key);
    if let Some(loc) = pl.local.as_mut() {
        clear_empty_opt_str(&mut loc.ore);
    }
    if let Some(hs) = pl.herb_site.as_mut() {
        clear_empty_opt_str(&mut hs.main_herb);
    }
    clear_empty_opt_val(&mut pl.holder);
    clear_empty_opt_val(&mut pl.owner_key);
    clear_empty_opt_val(&mut pl.hall_of);
}

fn normalize_province(pv: &mut ProvinceRecord) {
    clear_empty_opt_str(&mut pv.kind);
    clear_empty_opt_str(&mut pv.seat_kind);
    clear_empty_opt_str(&mut pv.seat_place);
    clear_empty_opt_val(&mut pv.main_good);
}

fn normalize_region(reg: &mut RegionRecord) {
    clear_empty_opt_str(&mut reg.name_han);
    clear_empty_opt_str(&mut reg.gloss);
    clear_empty_opt_val(&mut reg.holder);
}

fn normalize_sect(sc: &mut SectRecord) {
    clear_empty_opt_str(&mut sc.name_han);
    clear_empty_opt_str(&mut sc.gloss);
    clear_empty_opt_str(&mut sc.kind);
    clear_empty_opt_str(&mut sc.state);
    clear_empty_opt_str(&mut sc.status);
    clear_empty_opt_str(&mut sc.alignment);
    clear_empty_opt_str(&mut sc.alignment_name);
    clear_empty_opt_str(&mut sc.archetype);
    clear_empty_opt_str(&mut sc.specialty);
    clear_empty_opt_str(&mut sc.hq_place_id);
    clear_empty_opt_str(&mut sc.region_id);
    clear_empty_opt_str(&mut sc.leader_id);
    clear_empty_opt_str(&mut sc.lord_id);
    clear_empty_opt_str(&mut sc.cause);
    clear_empty_opt_val(&mut sc.doctrine);
    clear_empty_opt_val(&mut sc.ruin_slot);
}

fn normalize_great_project(gp: &mut GreatProjectRecord) {
    clear_empty_opt_str(&mut gp.founder_sect_id);
    clear_empty_opt_str(&mut gp.owner_player_id);
    clear_empty_opt_str(&mut gp.custom_name_en);
    clear_empty_opt_str(&mut gp.custom_name_vi);
    clear_empty_opt_str(&mut gp.lore_en);
    clear_empty_opt_str(&mut gp.lore_vi);
}

fn normalize_tie(tie: &mut TieRecord) {
    clear_empty_opt_val(&mut tie.favour);
    clear_empty_opt_val(&mut tie.outside_cap);
}

fn normalize_rating(rt: &mut RatingRecord) {
    clear_empty_opt_str(&mut rt.state);
    clear_empty_opt_str(&mut rt.sig);
    clear_empty_opt_str(&mut rt.version);
}

fn normalize_event(ev: &mut EventRecord) {
    clear_empty_opt_str(&mut ev.event_type);
    clear_empty_opt_str(&mut ev.kind);
    clear_empty_opt_str(&mut ev.text_key);
}

/// Normalizes all empty-string sentinel values (`Some("")` and nullable-ID
/// `Some(Value::String(""))`) to `None` across [`WorldDb`] tables (`IC-W17-M1-01`)
/// and idempotently heals legacy v1 `mk:*` market `{classes,crafted}` rows (`IC-W18-M1-01`).
///
/// Non-optional `String` fields (such as `GreatProjectRecord::work_mode`,
/// `EventFollowupRecord::{hook,hook_place_id,chain_id,followup_of}`,
/// `EventStoryRecord::stage_fired`, `EventRecord::text`, and required `id`/`name`)
/// are left untouched.
pub fn normalize_world_empty_sentinels(db: &mut WorldDb) {
    for (_, p) in db.people.iter_mut() {
        normalize_person(p);
    }
    for (_, it) in db.items.iter_mut() {
        normalize_item(it);
    }
    for (_, pl) in db.places.iter_mut() {
        normalize_place(pl);
    }
    for (_, pv) in db.provinces.iter_mut() {
        normalize_province(pv);
    }
    for (_, reg) in db.regions.iter_mut() {
        normalize_region(reg);
    }
    for (_, sc) in db.sects.iter_mut() {
        normalize_sect(sc);
    }
    for (_, gp) in db.great_projects.iter_mut() {
        normalize_great_project(gp);
    }
    for (_, tie) in db.ties.iter_mut() {
        normalize_tie(tie);
    }
    for (_, rt) in db.ratings.iter_mut() {
        normalize_rating(rt);
    }
    for (_, ev) in db.events.iter_mut() {
        normalize_event(ev);
    }
    for (key, mk) in db.markets.iter_mut() {
        if key.starts_with("mk:") {
            crate::import_tables::normalize_v1_market_classes(&mut mk.fields);
        }
    }
}
