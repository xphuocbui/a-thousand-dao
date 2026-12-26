//! Precomputed combat art and effect metadata (`AllocLibMeta`) for [`super::alloc_profile`].
//!
//! Mirrors `build_generator.gd:_alloc_lib_meta` (`2560-2665`), precomputing per-art
//! tag/element/flag masks and per-effect closed/flag/tag masks once per `GameData`.

use sim_core::OrdMap;
use sim_data::{CombatArtDef, CombatEffectDef, DataVal, GameData};
use sim_rules::dao::allocator_tables::{
    ELEMENT_TAG_MASK, PROF_CLOSED_ART_SPEED, PROF_CLOSED_BLOCK, PROF_CLOSED_CRIT,
    PROF_CLOSED_EVADE, PROF_CLOSED_HEAL, PROF_CLOSED_WARD, TAG_BUFF, TAG_BURN, TAG_COMPANION,
    TAG_CURSE, TAG_DEBUFF, TAG_FIRE, TAG_HEAL, TAG_ICE, TAG_OVER_TIME, TAG_PHYSICAL, TAG_POISON,
    TAG_SLOW, TAG_SOUL, TAG_WARD, TAG_WATER, TAG_WOOD, tag_bit_of,
};

pub(super) const AF_HEAL: u32 = 1 << 0;
pub(super) const AF_CURSE: u32 = 1 << 1;
pub(super) const AF_STATUS: u32 = 1 << 2;
pub(super) const AF_WARD: u32 = 1 << 3;
pub(super) const AF_SUMMON: u32 = 1 << 4;
pub(super) const AF_HP_COST: u32 = 1 << 5;
pub(super) const AF_EXPOSED: u32 = 1 << 6;
pub(super) const AF_BURN: u32 = 1 << 7;
pub(super) const AF_WOOD_BUFF: u32 = 1 << 8;
pub(super) const AF_WOOD_DEBUFF: u32 = 1 << 9;
pub(super) const AF_ICE: u32 = 1 << 10;
pub(super) const AF_SWORD: u32 = 1 << 11;
pub(super) const AF_TALISMAN: u32 = 1 << 12;
pub(super) const AF_SONG: u32 = 1 << 13;
pub(super) const AF_WATER_BUFF: u32 = 1 << 16;
pub(super) const AF_WATER_DEBUFF: u32 = 1 << 17;

#[derive(Debug, Default, Clone, Copy)]
pub(super) struct ArtMeta {
    pub(super) tags_mask: u32,
    pub(super) el_mask: u32,
    pub(super) flags: u32,
    pub(super) is_damaging: bool,
    pub(super) is_phys: bool,
}

#[derive(Debug, Default, Clone, Copy)]
pub(super) struct EffectMeta {
    pub(super) flags: u32,
    pub(super) extra_tags: u32,
    pub(super) closed_mask: u64,
    pub(super) has_reserve: bool,
}

/// Precomputed combat library metadata cached per [`GameData`] for O(1) profile assembly.
#[derive(Debug, Default, Clone)]
pub struct AllocLibMeta {
    pub(super) arts: OrdMap<String, ArtMeta>,
    pub(super) effects: OrdMap<String, EffectMeta>,
    pub(super) scope_el: OrdMap<String, String>,
}

impl AllocLibMeta {
    /// Builds [`AllocLibMeta`] from `gd` mirroring `build_generator.gd:_alloc_lib_meta`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut scope_el = OrdMap::new();
        if let Some(se) = gd
            .combat_engine
            .character_mods
            .get("scope_element")
            .and_then(DataVal::as_map)
        {
            for (k, v) in se.iter() {
                if let Some(s) = v.as_str() {
                    scope_el.insert(k.to_ascii_lowercase(), s.to_owned());
                }
            }
        }
        let mut arts = OrdMap::new();
        for (_, aid, a) in gd.combat_arts.iter() {
            arts.insert(aid.to_owned(), extract_art_meta(a, gd));
        }
        let mut effects = OrdMap::new();
        for (_, ek, ed) in gd.combat_effects.iter() {
            if !ed.not_run {
                effects.insert(ek.to_owned(), extract_effect_meta(ed, gd));
            }
        }
        Self {
            arts,
            effects,
            scope_el,
        }
    }
}

pub(super) fn short_effect_name(raw: &str) -> &str {
    raw.split(" (").next().unwrap_or(raw).trim()
}

fn f64_field(map: &OrdMap<String, DataVal>, key: &str) -> f64 {
    map.get(key).and_then(DataVal::as_f64).unwrap_or(0.0)
}

fn dataval_truthy(dv: &DataVal) -> bool {
    match dv {
        DataVal::Null => false,
        DataVal::Bool(b) => *b,
        DataVal::Int(i) => *i != 0,
        DataVal::Float(f) => *f != 0.0,
        DataVal::Str(s) => !s.is_empty(),
        DataVal::List(l) => !l.is_empty(),
        DataVal::Map(m) => !m.is_empty(),
    }
}

fn mark_status_flags(sid: &str, gd: &GameData, flags: &mut u32, tags: &mut u32) {
    if sid.is_empty() {
        return;
    }
    *flags |= AF_STATUS;
    if sid == "exposed" {
        *flags |= AF_EXPOSED;
    }
    if gd
        .combat_engine
        .status
        .get(sid)
        .is_some_and(|sd| sd.kind == "curse")
    {
        *flags |= AF_CURSE;
        *tags |= TAG_CURSE;
    }
}

fn extract_art_meta(a: &CombatArtDef, gd: &GameData) -> ArtMeta {
    let mut tmask = 0_u32;
    let mut emask = 0_u32;
    let mut aflags = 0_u32;
    let el_s = a.element.trim().to_ascii_lowercase();
    if !el_s.is_empty() {
        let eb = tag_bit_of(&el_s);
        tmask |= eb;
        emask |= eb & ELEMENT_TAG_MASK;
    }
    if let Some(extra_list) = a.fields.get("extra_elements").and_then(DataVal::as_list) {
        for ex in extra_list {
            if let Some(s) = ex.as_str() {
                let exb = tag_bit_of(s);
                tmask |= exb;
                emask |= exb & ELEMENT_TAG_MASK;
            }
        }
    }
    let is_phys = a.kind == "phys";
    if is_phys {
        tmask |= TAG_PHYSICAL;
    }
    let cd_v = a
        .fields
        .get("cooldown")
        .and_then(DataVal::as_f64)
        .unwrap_or(f64::from(a.cooldown));
    let mut has_heavy = false;
    for raw_tg in &a.tags {
        let tg = raw_tg.trim().to_ascii_lowercase();
        tmask |= tag_bit_of(&tg);
        match tg.as_str() {
            "heal" => aflags |= AF_HEAL,
            "curse" => aflags |= AF_CURSE,
            "ward" | "guard" | "shield" => aflags |= AF_WARD,
            "summon" | "companion" => aflags |= AF_SUMMON,
            "burn" => aflags |= AF_BURN,
            "ice" | "cold" | "frost" => aflags |= AF_ICE,
            "sword" | "saber" | "sabre" => aflags |= AF_SWORD,
            "talisman" => aflags |= AF_TALISMAN,
            "song" => aflags |= AF_SONG,
            "heavy" => has_heavy = true,
            _ => {}
        }
    }
    if has_heavy && cd_v >= 5.0 - 1e-9 {
        tmask |= TAG_SLOW;
    }
    if f64_field(&a.fields, "c_heal") > 0.0 {
        aflags |= AF_HEAL;
        tmask |= TAG_HEAL;
    }
    if f64_field(&a.fields, "hp_cost") > 0.0 {
        aflags |= AF_HP_COST;
    }
    let c_art = f64_field(&a.fields, "c_art");
    let soul_pct = f64_field(&a.fields, "soul_pct");
    let soul_part = f64_field(&a.fields, "soul_part");
    let is_damaging = c_art > 0.0 || soul_pct > 0.0;
    if soul_pct > 0.0 || soul_part > 0.0 {
        tmask |= TAG_SOUL;
    }
    if a.fields
        .get("buff")
        .is_some_and(|v| !matches!(v, DataVal::Null))
    {
        tmask |= TAG_BUFF;
        if (emask & TAG_WOOD) != 0 {
            aflags |= AF_WOOD_BUFF;
        }
        if (emask & TAG_WATER) != 0 {
            aflags |= AF_WATER_BUFF;
        }
    }
    if a.fields
        .get("debuff")
        .is_some_and(|v| !matches!(v, DataVal::Null))
    {
        tmask |= TAG_DEBUFF;
        if (emask & TAG_FIRE) != 0 {
            aflags |= AF_BURN;
            tmask |= TAG_BURN | TAG_OVER_TIME;
        }
        if (emask & TAG_WOOD) != 0 {
            aflags |= AF_WOOD_DEBUFF;
            tmask |= TAG_POISON | TAG_OVER_TIME;
        }
        if (emask & TAG_WATER) != 0 {
            aflags |= AF_WATER_DEBUFF;
        }
        if (emask & TAG_ICE) != 0 {
            aflags |= AF_ICE;
        }
    }
    if (emask & TAG_ICE) != 0 {
        aflags |= AF_ICE;
    }
    if let Some(statuses) = a.fields.get("statuses").and_then(DataVal::as_list) {
        for st_v in statuses {
            if let Some(sid_raw) = st_v.get("id").and_then(DataVal::as_str) {
                let sid = sid_raw.trim().to_ascii_lowercase();
                mark_status_flags(&sid, gd, &mut aflags, &mut tmask);
            }
        }
    }
    for lst_k in ["steps", "empower"] {
        if let Some(list) = a.fields.get(lst_k).and_then(DataVal::as_list) {
            for sp_v in list {
                let Some(sp) = sp_v.as_map() else {
                    continue;
                };
                if f64_field(sp, "c_heal") > 0.0 || sp.get("heal").is_some_and(dataval_truthy) {
                    aflags |= AF_HEAL;
                    tmask |= TAG_HEAL;
                }
            }
        }
    }
    if let Some(eff_list) = a.fields.get("effects").and_then(DataVal::as_list) {
        for ef_v in eff_list {
            if let Some(do_list) = ef_v.get("do").and_then(DataVal::as_list) {
                for act_v in do_list {
                    let Some(act) = act_v.as_map() else {
                        continue;
                    };
                    if act.contains_key("heal") {
                        aflags |= AF_HEAL;
                        tmask |= TAG_HEAL;
                    }
                    if act.contains_key("shield") || act.contains_key("protect") {
                        aflags |= AF_WARD;
                        tmask |= TAG_WARD;
                    }
                    if act.contains_key("summon") {
                        aflags |= AF_SUMMON;
                        tmask |= TAG_COMPANION;
                    }
                    if let Some(as_v) = act.get("apply_status") {
                        let sid = as_v
                            .get("id")
                            .and_then(DataVal::as_str)
                            .or_else(|| as_v.as_str())
                            .unwrap_or("")
                            .trim()
                            .to_ascii_lowercase();
                        aflags |= AF_STATUS;
                        mark_status_flags(&sid, gd, &mut aflags, &mut tmask);
                    }
                }
            }
        }
    }
    ArtMeta {
        tags_mask: tmask,
        el_mask: emask,
        flags: aflags,
        is_damaging,
        is_phys,
    }
}

pub(super) fn extract_effect_meta(ed: &CombatEffectDef, gd: &GameData) -> EffectMeta {
    let mut eflags = 0_u32;
    let mut etags = 0_u32;
    let mut closed_mask = 0_u64;
    if ed.no_ward {
        closed_mask |= PROF_CLOSED_WARD;
    }
    for ln in &ed.lines {
        if ln.key == "healing_taken_pct" && ln.value <= -50.0 {
            closed_mask |= PROF_CLOSED_HEAL;
        }
    }
    let has_reserve = ed
        .reserve
        .as_ref()
        .is_some_and(|v| !matches!(v, DataVal::Null));
    for r in &ed.records {
        for act in &r.actions {
            match act.verb.as_str() {
                "heal" => {
                    eflags |= AF_HEAL;
                    etags |= TAG_HEAL;
                }
                "shield" | "protect" => {
                    eflags |= AF_WARD;
                    etags |= TAG_WARD;
                }
                "summon" => {
                    eflags |= AF_SUMMON;
                    etags |= TAG_COMPANION;
                }
                "apply_status" => {
                    let sid = act
                        .payload
                        .get("id")
                        .and_then(DataVal::as_str)
                        .or_else(|| act.payload.as_str())
                        .unwrap_or("")
                        .trim()
                        .to_ascii_lowercase();
                    eflags |= AF_STATUS;
                    mark_status_flags(&sid, gd, &mut eflags, &mut etags);
                }
                "add_stack" => {
                    let ael = act
                        .payload
                        .get("element")
                        .and_then(DataVal::as_str)
                        .unwrap_or("")
                        .trim()
                        .to_ascii_lowercase();
                    let akd = act
                        .payload
                        .get("kind")
                        .and_then(DataVal::as_str)
                        .unwrap_or("")
                        .trim()
                        .to_ascii_lowercase();
                    etags |= tag_bit_of(&ael) | tag_bit_of(&akd);
                    match (ael.as_str(), akd.as_str()) {
                        ("fire", "debuff") => {
                            eflags |= AF_BURN;
                            etags |= TAG_BURN | TAG_OVER_TIME;
                        }
                        ("wood", "buff") => eflags |= AF_WOOD_BUFF,
                        ("wood", "debuff") => {
                            eflags |= AF_WOOD_DEBUFF;
                            etags |= TAG_POISON | TAG_OVER_TIME;
                        }
                        ("water", "buff") => eflags |= AF_WATER_BUFF,
                        ("water", "debuff") => eflags |= AF_WATER_DEBUFF,
                        ("ice", _) => eflags |= AF_ICE,
                        _ => {}
                    }
                }
                "mod" if r.on == "always" => {
                    if let Some(md) = act.payload.as_map() {
                        if f64_field(md, "no_block") > 0.0 || f64_field(md, "block") <= -50.0 {
                            closed_mask |= PROF_CLOSED_BLOCK;
                        }
                        if f64_field(md, "no_evade") > 0.0 {
                            closed_mask |= PROF_CLOSED_EVADE;
                        }
                        if f64_field(md, "crit") <= -100.0 {
                            closed_mask |= PROF_CLOSED_CRIT;
                        }
                        if f64_field(md, "speed_locked") > 0.0 {
                            closed_mask |= PROF_CLOSED_ART_SPEED;
                        }
                    }
                }
                _ => {}
            }
        }
    }
    for rule in &ed.art_tag_grant {
        for rt in &rule.add_tags {
            etags |= tag_bit_of(rt);
        }
        if let Some(also) = rule.also_element.as_deref() {
            etags |= tag_bit_of(also);
        }
    }
    EffectMeta {
        flags: eflags,
        extra_tags: etags,
        closed_mask,
        has_reserve,
    }
}
