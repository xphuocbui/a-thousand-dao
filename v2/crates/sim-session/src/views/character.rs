//! Live `CharacterDetail` and `Inventory` view builders backed by 8-phase `StatSheet`.

use serde_json::Value;
use sim_api::{
    CharacterTieSummaryDto, CharacterView, CongPhapSlotDto, EquipSlotDto, FormationSummaryDto,
    InventoryView, ItemCardDto, SetBonusDto, StatSheetRowDto, TraitRowDto,
};
use sim_core::{Breakdown, OrdMap, PersonId, text_norm};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::character::{
    LinhCan, SheetContext, base_thien_phu, build_with_context, effective_talent, lifespan_max,
};
use sim_rules::items;
use sim_state::{SessionState, WorldDb};

pub use super::resolve_portrait_path;
use super::{
    equipped_slot_map, humanize_stat_or_art_label, len_u32, place_name, realm_display_name,
    resolve_person_id, sect_name, sect_rank_label,
};

const FALLBACK_STATS: [&str; 12] = [
    "attack_pct",
    "defense_pct",
    "health_pct",
    "linh_luc_max_pct",
    "crit_pct",
    "evade_pct",
    "cultivation_speed_pct",
    "breakthrough_chance",
    "than_thuc",
    "khi_huyet_max",
    "linh_luc_regen",
    "lifespan_max",
];

const TALENT_ROWS: [(&str, &str); 6] = [
    ("ngo_tinh", "Ngộ tính"),
    ("can_cot", "Căn cốt"),
    ("than_hon", "Thần hồn"),
    ("khi_van", "Khí vận"),
    ("dao_tam", "Đạo tâm"),
    ("mi_luc", "Mị lực"),
];

const LINH_CAN_ROWS: [(&str, &str); 5] = [
    ("moc", "Linh căn · Mộc"),
    ("hoa", "Linh căn · Hỏa"),
    ("tho", "Linh căn · Thổ"),
    ("kim", "Linh căn · Kim"),
    ("thuy", "Linh căn · Thủy"),
];

/// Builds a live [`CharacterView`] backed by `WorldDb` and `sim_rules::character::build_with_context`.
#[must_use]
pub fn build_character_detail(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<CharacterView> {
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);

    let owner_key = person.id.clone();
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid).cloned())
        .collect();
    let mut item_by_id: OrdMap<String, ItemRecord> = OrdMap::new();
    for it in &owned_items {
        item_by_id.insert(it.id.clone(), it.clone());
    }

    let ctx = SheetContext {
        items: &owned_items,
        ..SheetContext::default()
    };
    let sheet = build_with_context(gd, person, &ctx, &[]);
    let linh_can = LinhCan::from_person(person);
    let stats = collect_stat_rows(gd, person, &sheet, &linh_can);

    let cong_phap = build_cong_phap_slots(person);
    let slot_map = equipped_slot_map(person);
    let mut gear = Vec::new();
    for (slot, item_id) in slot_map.iter() {
        let item = item_by_id.get(item_id);
        gear.push(EquipSlotDto {
            slot: slot.clone(),
            item_id: Some(item_id.clone()),
            item_name: item
                .and_then(|it| it.name.clone())
                .or_else(|| Some(item_id.clone())),
            grade: item.and_then(|it| it.grade).map_or(0, |g| g.max(0) as u32),
            controlled: item.is_some(),
        });
    }

    let traits = build_traits(person, gd);
    let ties = build_tie_summaries(pid, db);
    let formation = build_formation_summary(person, gd);

    let combat_rating = db
        .ratings
        .get(&person.id)
        .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)));
    let max_life = if game_data.is_some() {
        lifespan_max(person, gd, &sheet).total
    } else {
        person.lifespan_bonus + 100.0 * (person.realm_index.max(0) + 1) as f64
    };

    Some(CharacterView {
        person_id: person.id.clone(),
        name: person.name.clone(),
        nickname: person.nickname.clone(),
        is_player: person.is_player,
        alive: person.alive,
        age: person.age,
        lifespan_max: max_life,
        realm_index: person.realm_index as i32,
        realm_name: realm_display_name(game_data, person.realm_index),
        stage: person.stage as i32,
        level: person.level as i32,
        tu_vi: person.tu_vi,
        dan_doc: person.dan_doc,
        tam_ma: person.tam_ma,
        sect_id: person.sect_id.clone(),
        sect_name: sect_name(db, person.sect_id.as_deref()),
        sect_rank: person
            .sect_rank
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .map(sect_rank_label),
        location_id: person.location_id.clone(),
        location_name: place_name(db, person.location_id.as_deref()),
        balance_lt: db.ledger.person_balance(pid),
        combat_rating,
        stats,
        cong_phap,
        gear,
        traits,
        ties,
        formation,
    })
}

/// Builds a live paginated [`InventoryView`] for the active player.
#[must_use]
pub fn build_inventory(
    filter: Option<&str>,
    category: Option<&str>,
    offset: u32,
    limit: u32,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> InventoryView {
    let Some(pid) = resolve_person_id(None, session, db) else {
        return InventoryView {
            filter: filter.map(str::to_owned),
            category: category.map(str::to_owned),
            offset,
            limit,
            total: 0,
            items: Vec::new(),
            set_bonuses: Vec::new(),
            material_count: 0,
            pill_count: 0,
            balance_lt: 0.0,
        };
    };
    let Some(person) = db.people.get(pid) else {
        return InventoryView {
            filter: filter.map(str::to_owned),
            category: category.map(str::to_owned),
            offset,
            limit,
            total: 0,
            items: Vec::new(),
            set_bonuses: Vec::new(),
            material_count: 0,
            pill_count: 0,
            balance_lt: 0.0,
        };
    };

    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);
    let slot_map = equipped_slot_map(person);
    let mut item_to_slot: OrdMap<String, String> = OrdMap::new();
    for (slot, iid) in slot_map.iter() {
        item_to_slot.insert(iid.clone(), slot.clone());
    }

    let mut material_count = 0_u32;
    let mut pill_count = 0_u32;
    let mut item_by_id: OrdMap<String, ItemRecord> = OrdMap::new();
    let mut cards = Vec::new();
    let folded_query = filter.map(text_norm::fold).filter(|s| !s.is_empty());
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");

    for &iid in db.items_by_owner(&person.id) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        item_by_id.insert(it.id.clone(), it.clone());
        let kind = it.kind.clone().unwrap_or_else(|| "misc".to_owned());
        if kind == "material" {
            material_count = material_count.saturating_add(1);
        } else if kind == "pill" {
            pill_count = pill_count.saturating_add(1);
        }
        if let Some(ref cat) = cat_filter
            && !kind.to_ascii_lowercase().contains(cat)
        {
            continue;
        }
        let name = it.name.clone().unwrap_or_else(|| it.id.clone());
        if let Some(ref q) = folded_query {
            let hay = text_norm::fold(&format!("{name} {kind} {}", it.id));
            if !hay.contains(q) {
                continue;
            }
        }
        let eq_slot = item_to_slot.get(&it.id).cloned();
        let stat_labels = items::all_lines(it)
            .into_iter()
            .take(6)
            .map(|line| format!("{}: {:+.2}", line.stat, line.value))
            .collect();
        cards.push(ItemCardDto {
            id: it.id.clone(),
            name,
            kind,
            template_id: it.template_id.clone(),
            element: it.element.clone(),
            grade: it.grade.unwrap_or(0) as i32,
            rarity: it.rarity.unwrap_or(0) as i32,
            qty: it.qty.unwrap_or(1.0),
            value_lt: it.value.unwrap_or(0.0),
            equipped: eq_slot.is_some(),
            equipped_slot: eq_slot,
            bound: it.bound.unwrap_or(false),
            controlled: true,
            overflow: false,
            set_id: it.named.clone(),
            stat_labels,
        });
    }

    let total = len_u32(cards.len());
    let applied_limit = limit.clamp(1, 500);
    let page: Vec<ItemCardDto> = cards
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .collect();

    let set_bonuses = build_set_bonuses(gd, &slot_map, &item_by_id);

    InventoryView {
        filter: filter.map(str::to_owned),
        category: category.map(str::to_owned),
        offset,
        limit: applied_limit,
        total,
        items: page,
        set_bonuses,
        material_count,
        pill_count,
        balance_lt: db.ledger.person_balance(pid),
    }
}

fn collect_stat_rows(
    gd: &GameData,
    person: &PersonRecord,
    sheet: &sim_rules::character::StatSheet,
    linh_can: &LinhCan,
) -> Vec<StatSheetRowDto> {
    let mut keys: Vec<String> = if !gd.character_stat_labels.labels.is_empty() {
        gd.character_stat_labels.labels.keys().cloned().collect()
    } else {
        FALLBACK_STATS.iter().map(|s| (*s).to_owned()).collect()
    };
    keys.retain(|k| !TALENT_ROWS.iter().any(|(tk, _)| *tk == k.as_str()));
    keys.sort();
    let mut rows: Vec<StatSheetRowDto> = keys
        .into_iter()
        .take(48)
        .map(|key| {
            let meta = gd.character_stat_labels.labels.get(&key);
            let raw_label = meta.map_or_else(|| key.as_str(), |m| m.name.as_str());
            let label = humanize_stat_or_art_label(raw_label);
            let unit = meta.map_or_else(|| "flat".to_owned(), |m| m.unit.clone());
            let breakdown = sheet.explain(&key);
            StatSheetRowDto {
                total: breakdown.total,
                key,
                label,
                unit,
                breakdown,
            }
        })
        .collect();

    for (key, fallback_label) in TALENT_ROWS {
        let meta = gd.character_stat_labels.labels.get(&key.to_owned());
        let label = meta.map_or_else(
            || fallback_label.to_owned(),
            |m| humanize_stat_or_art_label(m.name.as_str()),
        );
        let base = base_thien_phu(person, key);
        let mod_bd = sheet.explain(key);
        let total = if base > 0.0 || mod_bd.total != 0.0 {
            effective_talent(gd, person, sheet, key)
        } else {
            0.0
        };
        let mut breakdown = Breakdown::new(key);
        breakdown.base("innate", base);
        for step in &mod_bd.steps {
            breakdown.add(step.label_key.clone(), step.value);
        }
        if (breakdown.total - total).abs() > 1e-9 {
            breakdown.add("clamp", total - breakdown.total);
        }
        rows.push(StatSheetRowDto {
            key: key.to_owned(),
            label,
            unit: "flat".to_owned(),
            total,
            breakdown,
        });
    }

    for (el, label) in LINH_CAN_ROWS {
        let key = format!("linh_can_{el}");
        let el_owned = el.to_owned();
        let has_root = linh_can.has(el);
        let base_purity = linh_can.elements.get(&el_owned).copied().unwrap_or(0.0);
        let road_purity = linh_can.road.get(&el_owned).copied().unwrap_or(0.0);
        let total = if has_root { linh_can.purity(el) } else { 0.0 };
        let mut breakdown = Breakdown::new(&key);
        breakdown.base("innate", if has_root { base_purity } else { 0.0 });
        if has_root && road_purity != 0.0 {
            breakdown.add("dao_do_road", road_purity);
        }
        rows.push(StatSheetRowDto {
            key,
            label: label.to_owned(),
            unit: "flat".to_owned(),
            total,
            breakdown,
        });
    }

    rows
}

fn build_cong_phap_slots(person: &PersonRecord) -> Vec<CongPhapSlotDto> {
    let mut slots = Vec::new();
    let push_slot = |out: &mut Vec<CongPhapSlotDto>, slot: &str, tid: Option<&str>| {
        let tech = tid.and_then(|k| person.techniques.get(&k.to_owned()));
        let name = tech
            .and_then(|t| t.def.as_deref())
            .map(|d| d.name.as_str())
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| {
                tid.filter(|s| !s.trim().is_empty())
                    .map(humanize_stat_or_art_label)
            })
            .unwrap_or_else(|| "Empty".to_owned());
        let layer = tech.and_then(|t| t.layer).unwrap_or(0).max(0) as u32;
        let elements = tech
            .and_then(|t| t.def.as_deref())
            .map(|d| d.names.clone())
            .unwrap_or_default();
        out.push(CongPhapSlotDto {
            slot: slot.to_owned(),
            tech_id: tid.map(str::to_owned),
            name,
            layer,
            elements,
        });
    };
    push_slot(&mut slots, "main", person.main_tech.as_deref());
    push_slot(&mut slots, "second", person.second_tech.as_deref());
    for (idx, tid) in person.aux_tech.iter().enumerate() {
        push_slot(&mut slots, &format!("aux:{idx}"), Some(tid.as_str()));
    }
    slots
}

fn build_traits(person: &PersonRecord, gd: &GameData) -> Vec<TraitRowDto> {
    let mut out = Vec::new();
    let push_trait = |dst: &mut Vec<TraitRowDto>, cat: &str, tid: &str| {
        if tid.is_empty() {
            return;
        }
        if let Some(def) = gd.traits.get_by_key(tid) {
            dst.push(TraitRowDto {
                id: def.id.clone(),
                category: def.category.clone(),
                name: def.name.clone(),
            });
        } else {
            dst.push(TraitRowDto {
                id: tid.to_owned(),
                category: cat.to_owned(),
                name: humanize_stat_or_art_label(tid),
            });
        }
    };
    if let Some(nt) = person.npc_traits.as_ref() {
        for tid in &nt.personality {
            push_trait(&mut out, "personality", tid);
        }
        if let Some(tid) = nt.calling.as_deref() {
            push_trait(&mut out, "calling", tid);
        }
        if let Some(tid) = nt.upbringing.as_deref() {
            push_trait(&mut out, "upbringing", tid);
        }
        if let Some(tid) = nt.lifestyle.as_deref() {
            push_trait(&mut out, "lifestyle", tid);
        }
        for tid in &nt.fate {
            push_trait(&mut out, "fate", tid);
        }
        for tid in &nt.path {
            push_trait(&mut out, "path", tid);
        }
        for tid in &nt.health {
            push_trait(&mut out, "health", tid);
        }
        for g in &nt.gained {
            push_trait(&mut out, "gained", &g.id);
        }
        for t in &nt.talent {
            push_trait(&mut out, "talent", &t.id);
        }
        if let Some(c) = nt.coping.as_ref() {
            push_trait(&mut out, "coping", &c.id);
        }
    }
    for v in &person.traits {
        if let Some(tid) = v.as_str() {
            if let Some(def) = gd.traits.get_by_key(tid) {
                out.push(TraitRowDto {
                    id: def.id.clone(),
                    category: def.category.clone(),
                    name: def.name.clone(),
                });
            } else {
                out.push(TraitRowDto {
                    id: tid.to_owned(),
                    category: "trait".to_owned(),
                    name: humanize_stat_or_art_label(tid),
                });
            }
        }
    }
    out
}

fn build_tie_summaries(pid: PersonId, db: &WorldDb) -> Vec<CharacterTieSummaryDto> {
    let self_id = pid.to_string();
    let mut out = Vec::new();
    for &tid in db.ties_by_person(pid).iter().take(12) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let other_id = if tie.a == self_id { &tie.b } else { &tie.a };
        let other_name = other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid))
            .map_or_else(|| other_id.clone(), |p| p.name.clone());
        let pinned = tie.pin.is_some();
        let relation = tie
            .pin
            .as_ref()
            .and_then(|p| p.as_object())
            .and_then(|m| m.keys().next())
            .cloned()
            .or_else(|| tie.feud.as_ref().map(|_| "feud".to_owned()))
            .unwrap_or_else(|| "soft".to_owned());
        let score = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("affinity").or_else(|| s.get("score")))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        out.push(CharacterTieSummaryDto {
            target_id: other_id.clone(),
            target_name: other_name,
            relation,
            score,
            pinned,
        });
    }
    out
}

fn build_formation_summary(person: &PersonRecord, gd: &GameData) -> FormationSummaryDto {
    let diag = person.diagram.as_ref();
    let diagram_id = diag.and_then(|d| {
        if !d.id.is_empty() {
            Some(d.id.clone())
        } else {
            d.diagram_id.clone()
        }
    });
    let diagram_name = diagram_id
        .as_deref()
        .and_then(|id| gd.crafting_diagrams.diagrams.get_by_key(id))
        .map_or_else(
            || diagram_id.clone().unwrap_or_else(|| "None".to_owned()),
            |d| d.name.clone(),
        );
    let slotted_arts = diag.map_or(0, |d| {
        d.slots.iter().filter(|s| s.art_id.is_some()).count() as u32
    });
    FormationSummaryDto {
        preset_slot: "default".to_owned(),
        diagram_id,
        diagram_name,
        slotted_arts,
    }
}

fn build_set_bonuses(
    gd: &GameData,
    slot_map: &OrdMap<String, String>,
    item_by_id: &OrdMap<String, ItemRecord>,
) -> Vec<SetBonusDto> {
    let mut counts: OrdMap<String, u32> = OrdMap::new();
    for (_, iid) in slot_map.iter() {
        if let Some(it) = item_by_id.get(iid)
            && let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
        {
            for (_, set_key, set_def) in gd.items_sets.sets.iter() {
                if set_def.pieces.iter().any(|p| p == named) {
                    let prev = counts.get(&set_key.to_owned()).copied().unwrap_or(0);
                    counts.insert(set_key.to_owned(), prev.saturating_add(1));
                }
            }
        }
    }
    let mut out = Vec::new();
    for (set_id, worn) in counts.iter() {
        let Some(def) = gd.items_sets.sets.get_by_key(set_id) else {
            continue;
        };
        for bonus in &def.bonuses {
            let summary = bonus
                .mods
                .iter()
                .map(|m| format!("{}: {:+.2}", m.stat, m.value))
                .collect();
            out.push(SetBonusDto {
                set_id: set_id.clone(),
                set_name: def.name.clone(),
                worn_pieces: *worn,
                required_pieces: bonus.pieces,
                active: *worn >= bonus.pieces,
                summary,
            });
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_data::records_entities::ThienPhuRecord;

    #[test]
    fn collect_stat_rows_emits_live_talents_and_linh_can_purities() {
        let gd = GameData::empty();
        let person = PersonRecord {
            id: "p_test".to_owned(),
            thien_phu: Some(ThienPhuRecord {
                ngo_tinh: 33.0,
                can_cot: 67.0,
                than_hon: 34.0,
                khi_van: 33.0,
                dao_tam: 48.0,
                mi_luc: 31.0,
                nghi_luc: 0.0,
            }),
            linh_can: Some(serde_json::json!({
                "elements": { "tho": 45.0, "kim": 35.0 },
                "variants": {},
                "road": { "tho": 5.0 },
            })),
            ..PersonRecord::default()
        };

        let sheet = build_with_context(&gd, &person, &SheetContext::default(), &[]);
        let lc = LinhCan::from_person(&person);
        let rows = collect_stat_rows(&gd, &person, &sheet, &lc);

        let find = |k: &str| rows.iter().find(|r| r.key == k).map(|r| r.total);
        assert_eq!(find("ngo_tinh"), Some(33.0));
        assert_eq!(find("can_cot"), Some(67.0));
        assert_eq!(find("than_hon"), Some(34.0));
        assert_eq!(find("khi_van"), Some(33.0));
        assert_eq!(find("dao_tam"), Some(48.0));
        assert_eq!(find("mi_luc"), Some(31.0));
        assert_eq!(find("linh_can_tho"), Some(50.0));
        assert_eq!(find("linh_can_kim"), Some(35.0));
        assert_eq!(find("linh_can_moc"), Some(0.0));
        assert_eq!(find("linh_can_hoa"), Some(0.0));
        assert_eq!(find("linh_can_thuy"), Some(0.0));
    }
}
