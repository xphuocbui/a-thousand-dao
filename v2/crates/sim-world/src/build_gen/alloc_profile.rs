//! Build-aware [`AllocProfile`] construction porting `build_generator.gd:2187-2843`.
//!
//! Uses precomputed [`AllocLibMeta`] to assemble the full 37-bit `PROF_*` flag mask,
//! 31-bit `active_tags` / `dmg_tags` / `art_els` masks, and per-art `ProfArtEntry` table
//! so all 48 `KS_NEVER_GREEDY` guards, keystone synergy/forbid rules, `PROF_CLOSED_*` flags,
//! and scoped-mod coherence penalties operate on live NPCs (`RC6-03-P0-06`).

use serde_json::Value;
use sim_core::{ItemId, OrdMap};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::dao::allocator::{AllocProfile, ProfArtEntry};
use sim_rules::dao::allocator_tables::{
    ELEMENT_TAG_MASK, PROF_ACTIVE, PROF_BOOST_SYNERGY_KS, PROF_FORBID_KEYSTONES,
    PROF_HAS_BUILD_ARTS, PROF_HAS_COMPANION, PROF_HAS_CURSE, PROF_HAS_HEAL, PROF_HAS_RESERVE,
    PROF_HAS_STATUS, PROF_HAS_WARD, PROF_KS_ALL_SWORD, PROF_KS_HAS_BURN, PROF_KS_HAS_EXPOSED,
    PROF_KS_HAS_FORMATION, PROF_KS_HAS_HP_COST, PROF_KS_HAS_ICE, PROF_KS_HAS_PILL, PROF_KS_HAS_SET,
    PROF_KS_HAS_SONG, PROF_KS_HAS_TALISMAN, PROF_KS_HAS_WATER_BUFF, PROF_KS_HAS_WATER_STACK,
    PROF_KS_HAS_WOOD_BUFF, PROF_KS_HAS_WOOD_DEBUFF, PROF_KS_HEAVY_GEAR, PROF_KS_HEAVY_HEAL,
    PROF_KS_MANY_ARTS, PROF_KS_NO_BLOCK, PROF_KS_NO_EVADE, PROF_LIMIT_ONE_KEYSTONE,
    PROF_MULTI_COMPANION, TAG_PILL, tag_bit_of,
};
use sim_rules::dao::tree::{DaoDoGraph, NodeKind};
use sim_rules::items::extract_equipped_ids;
use sim_state::WorldDb;

pub use crate::build_gen::alloc_profile_meta::AllocLibMeta;
use crate::build_gen::alloc_profile_meta::{
    AF_BURN, AF_CURSE, AF_EXPOSED, AF_HEAL, AF_HP_COST, AF_ICE, AF_SONG, AF_STATUS, AF_SUMMON,
    AF_SWORD, AF_TALISMAN, AF_WARD, AF_WATER_BUFF, AF_WATER_DEBUFF, AF_WOOD_BUFF, AF_WOOD_DEBUFF,
    extract_effect_meta, short_effect_name,
};

/// Returns `true` when `person` represents an authored cast character (`build_generator.gd:2187`).
#[must_use]
pub fn is_rec_authored_cast(person: &PersonRecord) -> bool {
    person.created_by.as_deref() == Some("cast")
        || person.cast_key.as_deref().is_some_and(|s| !s.is_empty())
}

/// Builds a full [`AllocProfile`] for `person` (with `allow_synergy_ks = false`).
#[must_use]
pub fn build_alloc_profile(
    db: &WorldDb,
    person: &PersonRecord,
    graph: &DaoDoGraph,
    gd: &GameData,
    is_authored_cast: bool,
) -> AllocProfile {
    build_alloc_profile_opts(db, person, graph, gd, is_authored_cast, false)
}

/// Builds a full [`AllocProfile`] for `person` with explicit `allow_synergy_ks`.
#[must_use]
pub fn build_alloc_profile_opts(
    db: &WorldDb,
    person: &PersonRecord,
    graph: &DaoDoGraph,
    gd: &GameData,
    is_authored_cast: bool,
    allow_synergy_ks: bool,
) -> AllocProfile {
    let meta = AllocLibMeta::from_game_data(gd);
    build_alloc_profile_with_meta(&AllocProfileCtx {
        db,
        person,
        tree_nodes: &person.tree_nodes,
        graph,
        gd,
        meta: &meta,
        is_authored_cast,
        allow_synergy_ks,
    })
}

/// Builds a minimal [`AllocProfile`] from open tree nodes alone (used by the frozen
/// [`crate::build_gen::allocate_npc_build`] cross-crate seam when no `PersonRecord` is passed).
#[must_use]
pub fn build_alloc_profile_from_open_nodes(
    graph: &DaoDoGraph,
    open_ids: &[u32],
    realm_index: u32,
    gd: &GameData,
) -> AllocProfile {
    let mut init_ks_count = 0_u32;
    let mut active_tags = 0_u32;
    let mut closed_flags = 0_u64;
    let mut has_reserve = false;
    let mut agg_af = 0_u32;
    let mut block_inv = 0.0_f64;
    let mut evade_inv = 0.0_f64;
    for &nid in open_ids {
        let Some(nd) = graph.node(nid) else {
            continue;
        };
        if nd.kind == NodeKind::Keystone {
            init_ks_count += 1;
        }
        if let Some(eff) = nd.effect.as_deref() {
            let short = short_effect_name(eff);
            if let Some(ed) = gd.combat_effects.get_by_key(short)
                && !ed.not_run
            {
                let em = extract_effect_meta(ed, gd);
                agg_af |= em.flags;
                active_tags |= em.extra_tags;
                closed_flags |= em.closed_mask;
                has_reserve |= em.has_reserve;
            }
        }
        for m in &nd.mods {
            if (m.stat == "block_rating" || m.stat == "block_pct") && m.scope.is_empty() {
                block_inv += m.value;
            } else if m.stat == "evade_pct" && m.scope.is_empty() {
                evade_inv += m.value;
            } else if m.stat == "stack_grant" {
                for s in &m.scope {
                    active_tags |= tag_bit_of(s);
                }
            }
        }
    }
    let mut flags = PROF_ACTIVE | PROF_LIMIT_ONE_KEYSTONE | closed_flags;
    if realm_index >= 2 && init_ks_count == 0 {
        flags |= PROF_BOOST_SYNERGY_KS;
    }
    for (af, pf) in [
        (AF_SUMMON, PROF_HAS_COMPANION),
        (AF_HEAL, PROF_HAS_HEAL),
        (AF_CURSE, PROF_HAS_CURSE),
        (AF_STATUS, PROF_HAS_STATUS),
        (AF_WARD, PROF_HAS_WARD),
    ] {
        if (agg_af & af) != 0 {
            flags |= pf;
        }
    }
    if has_reserve {
        flags |= PROF_HAS_RESERVE;
    }
    if block_inv >= 10.0 {
        flags |= PROF_KS_NO_BLOCK;
    }
    if evade_inv >= 10.0 {
        flags |= PROF_KS_NO_EVADE;
    }
    AllocProfile {
        flags,
        active_tags,
        dmg_tags: 0,
        art_els: 0,
        art_entries: Vec::new(),
    }
}

#[derive(Default)]
struct ProfileAccum {
    active_tags: u32,
    dmg_tags: u32,
    art_els: u32,
    agg_af: u32,
    closed_flags: u64,
    art_count: u32,
    sword_art_count: u32,
    heal_art_count: u32,
    has_phys_art: bool,
    has_phys_dmg_art: bool,
    has_shield_gear: bool,
    has_ward: bool,
    has_reserve: bool,
    block_inv: f64,
    evade_inv: f64,
    gear_count: u32,
    art_entries: Vec<(u32, bool, bool)>,
    conv_phys_to_el: OrdMap<String, f64>,
    seen_arts: Vec<String>,
    seen_effs: Vec<String>,
}

impl ProfileAccum {
    fn add_art(&mut self, meta: &AllocLibMeta, aid: &str, extra_el_bit: u32) {
        let aid = aid.trim();
        if aid.is_empty() || self.seen_arts.iter().any(|s| s == aid) {
            return;
        }
        let Some(&am) = meta.arts.get(aid) else {
            return;
        };
        self.seen_arts.push(aid.to_owned());
        self.art_count += 1;
        let tm = am.tags_mask | extra_el_bit;
        let em = am.el_mask | (extra_el_bit & ELEMENT_TAG_MASK);
        self.art_entries.push((tm, am.is_damaging, am.is_phys));
        self.active_tags |= tm;
        self.art_els |= em;
        self.agg_af |= am.flags;
        if am.is_damaging {
            self.dmg_tags |= tm;
            self.has_phys_dmg_art |= am.is_phys;
        }
        self.has_phys_art |= am.is_phys;
        if (am.flags & AF_SWORD) != 0 {
            self.sword_art_count += 1;
        }
        if (am.flags & AF_HEAL) != 0 {
            self.heal_art_count += 1;
        }
    }

    fn add_eff_name(&mut self, meta: &AllocLibMeta, raw_name: &str) {
        let short = short_effect_name(raw_name);
        if short.is_empty() || self.seen_effs.iter().any(|s| s == short) {
            return;
        }
        let Some(&emd) = meta.effects.get(short) else {
            return;
        };
        self.seen_effs.push(short.to_owned());
        self.agg_af |= emd.flags;
        self.active_tags |= emd.extra_tags;
        self.closed_flags |= emd.closed_mask;
        self.has_reserve |= emd.has_reserve;
    }

    fn add_eff_dataval(&mut self, meta: &AllocLibMeta, dv: &DataVal) {
        let raw = dv
            .get("name")
            .and_then(DataVal::as_str)
            .or_else(|| dv.as_str())
            .unwrap_or("");
        self.add_eff_name(meta, raw);
    }

    fn add_eff_json(&mut self, meta: &AllocLibMeta, v: &Value) {
        let raw = v
            .get("name")
            .and_then(Value::as_str)
            .or_else(|| v.as_str())
            .unwrap_or("");
        self.add_eff_name(meta, raw);
    }

    fn scan_mod_line(&mut self, stat_k: &str, val: f64, scope: &[String]) {
        match stat_k {
            "block_rating" | "block_pct" if scope.is_empty() => self.block_inv += val,
            "evade_pct" if scope.is_empty() => self.evade_inv += val,
            "convert_pct" => {
                for raw_s in scope {
                    let ss = raw_s.trim().to_ascii_lowercase();
                    if let Some(tgt) = ss.strip_prefix("physical>") {
                        let next = self.conv_phys_to_el.get(tgt).copied().unwrap_or(0.0) + val;
                        self.conv_phys_to_el.insert(tgt.to_owned(), next);
                    }
                }
            }
            "stack_grant" => {
                for raw_s in scope {
                    self.active_tags |= tag_bit_of(raw_s);
                }
            }
            _ => {}
        }
    }
}

/// Borrowed inputs for cached [`AllocProfile`] assembly.
pub(crate) struct AllocProfileCtx<'a> {
    pub(crate) db: &'a WorldDb,
    pub(crate) person: &'a PersonRecord,
    pub(crate) tree_nodes: &'a [u32],
    pub(crate) graph: &'a DaoDoGraph,
    pub(crate) gd: &'a GameData,
    pub(crate) meta: &'a AllocLibMeta,
    pub(crate) is_authored_cast: bool,
    pub(crate) allow_synergy_ks: bool,
}

/// Builds a complete [`AllocProfile`] reusing a cached [`AllocLibMeta`] (`build_generator.gd:2560-2843`).
#[must_use]
pub(crate) fn build_alloc_profile_with_meta(ctx: &AllocProfileCtx<'_>) -> AllocProfile {
    let AllocProfileCtx {
        db,
        person,
        tree_nodes,
        graph,
        gd,
        meta,
        is_authored_cast,
        allow_synergy_ks,
    } = *ctx;
    let mut acc = ProfileAccum::default();

    // Pass 0: already-open tree nodes (keystone count + effects/mods).
    let mut init_ks_count = 0_u32;
    for &nid in tree_nodes {
        let Some(nd) = graph.node(nid) else {
            continue;
        };
        if nd.kind == NodeKind::Keystone {
            init_ks_count += 1;
        }
        if let Some(eff) = nd.effect.as_deref() {
            acc.add_eff_name(meta, eff);
        }
        for m in &nd.mods {
            acc.scan_mod_line(&m.stat, m.value, &m.scope);
        }
    }

    let realm_u = person.realm_index.max(0) as u32;
    let colonies_count = match person.insect_colonies.as_ref() {
        Some(Value::Array(arr)) => arr.len(),
        Some(Value::Object(map)) => map.len(),
        _ => 0,
    };
    let comp_total = person.beasts.len() + colonies_count;

    let mut pflags = PROF_ACTIVE;
    if is_authored_cast {
        if allow_synergy_ks && realm_u >= 2 && init_ks_count == 0 {
            pflags |= PROF_LIMIT_ONE_KEYSTONE | PROF_BOOST_SYNERGY_KS;
        } else {
            pflags |= PROF_FORBID_KEYSTONES;
        }
    } else {
        pflags |= PROF_LIMIT_ONE_KEYSTONE;
        if realm_u >= 2 && init_ks_count == 0 {
            pflags |= PROF_BOOST_SYNERGY_KS;
        }
    }
    if comp_total > 1 {
        pflags |= PROF_MULTI_COMPANION;
    }
    if comp_total > 0 {
        pflags |= PROF_HAS_COMPANION;
    }

    scan_slotted_techniques(&mut acc, person, gd, meta);
    let worn_named = scan_equipped_gear(&mut acc, db, person, gd, meta);
    let has_active_set = scan_active_sets(&mut acc, &worn_named, gd, meta);
    pack_alloc_profile(pflags, &acc, person, has_active_set)
}

fn scan_slotted_techniques(
    acc: &mut ProfileAccum,
    person: &PersonRecord,
    gd: &GameData,
    meta: &AllocLibMeta,
) {
    let mut slotted_keys: Vec<&str> = Vec::new();
    for opt in [person.main_tech.as_deref(), person.second_tech.as_deref()] {
        if let Some(k) = opt.filter(|s| !s.is_empty())
            && !slotted_keys.contains(&k)
        {
            slotted_keys.push(k);
        }
    }
    for ax in &person.aux_tech {
        if !ax.is_empty() && !slotted_keys.contains(&ax.as_str()) {
            slotted_keys.push(ax.as_str());
        }
    }
    for tk in slotted_keys {
        let Some(entry) = person.techniques.get(tk) else {
            continue;
        };
        let layer = entry.layer.unwrap_or(1);
        if let Some(def) = entry.def.as_deref() {
            for ab in &def.abilities {
                if layer >= ab.unlock_layer as i64 {
                    acc.add_art(meta, &ab.ability_id, 0);
                }
            }
            if !def.effects.is_empty() {
                for ef in &def.effects {
                    if ef
                        .get("unlock_layer")
                        .and_then(Value::as_i64)
                        .is_none_or(|ul| layer >= ul)
                    {
                        acc.add_eff_json(meta, ef);
                    }
                }
            } else {
                let tid = if def.tech_id.is_empty() {
                    tk
                } else {
                    def.tech_id.as_str()
                };
                if let Some(te_list) = gd.combat_library_meta.tech_effects.get(tid) {
                    for te in te_list {
                        if layer >= i64::from(te.unlock_layer) {
                            acc.add_eff_name(meta, &te.name);
                        }
                    }
                }
            }
            if let Some(passives) = def.passives.as_ref() {
                for pl in passives {
                    let st_k = pl
                        .get("key")
                        .or_else(|| pl.get("stat"))
                        .and_then(Value::as_str)
                        .unwrap_or("");
                    let val = pl.get("value").and_then(Value::as_f64).unwrap_or(0.0);
                    acc.scan_mod_line(st_k, val, &json_str_list(pl.get("scope")));
                }
            }
        } else {
            let tpl_key = entry.id.as_deref().unwrap_or(tk);
            let Some(tpl) = gd.items_cong_phap.templates.get_by_key(tpl_key) else {
                continue;
            };
            for ab in &tpl.abilities {
                let ul = ab
                    .get("unlock_layer")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1);
                if layer >= ul
                    && let Some(aid) = ab.get("ability_id").and_then(DataVal::as_str)
                {
                    acc.add_art(meta, aid, 0);
                }
            }
            if !tpl.effects.is_empty() {
                for ef in &tpl.effects {
                    if ef
                        .get("unlock_layer")
                        .and_then(DataVal::as_i64)
                        .is_none_or(|ul| layer >= ul)
                    {
                        acc.add_eff_dataval(meta, ef);
                    }
                }
            } else if let Some(te_list) = gd.combat_library_meta.tech_effects.get(tpl_key) {
                for te in te_list {
                    if layer >= i64::from(te.unlock_layer) {
                        acc.add_eff_name(meta, &te.name);
                    }
                }
            }
            for pl in &tpl.passives {
                let st_k = pl
                    .get("key")
                    .or_else(|| pl.get("stat"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                let val = pl.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
                acc.scan_mod_line(st_k, val, &dataval_str_list(pl.get("scope")));
            }
        }
    }
}

fn scan_equipped_gear(
    acc: &mut ProfileAccum,
    db: &WorldDb,
    person: &PersonRecord,
    gd: &GameData,
    meta: &AllocLibMeta,
) -> Vec<String> {
    let mut worn_named = Vec::new();
    for iid_s in extract_equipped_ids(person) {
        let Some(it) = iid_s.parse::<ItemId>().ok().and_then(|id| db.items.get(id)) else {
            continue;
        };
        acc.gear_count += 1;
        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty()) {
            worn_named.push(named.to_owned());
            let it_lib = gd.combat_items.get_by_key(named);
            let it_def = gd.named_items.get_by_key(named);
            if it_def.is_some_and(|d| d.base == "thuan") {
                acc.has_shield_gear = true;
                acc.has_ward = true;
            }
            if let Some(lib) = it_lib {
                for raw_aid in &lib.arts {
                    let aid = raw_aid
                        .as_str()
                        .or_else(|| raw_aid.get("id").and_then(DataVal::as_str))
                        .unwrap_or("");
                    acc.add_art(meta, aid, 0);
                }
                acc.has_ward |= !lib.wards.is_empty();
                acc.has_reserve |= !lib.reserve_arts.is_empty();
                for ef in &lib.effects {
                    acc.add_eff_dataval(meta, ef);
                }
            }
            if let Some(def) = it_def {
                acc.has_ward |= !def.wards.is_empty();
                acc.has_reserve |= !def.reserve_arts.is_empty();
                for ef in &def.effects {
                    acc.add_eff_dataval(meta, ef);
                }
                for m in &def.modifiers {
                    acc.scan_mod_line(&m.key, m.value, &m.scope);
                }
            }
        } else {
            let base_k = it.base.as_deref().unwrap_or("");
            if base_k == "thuan" {
                acc.has_shield_gear = true;
                acc.has_ward = true;
            }
            if let Some(b) = gd.combat_bases.get_by_key(base_k) {
                if b.roles.iter().any(|r| r == "weapon")
                    && let Some(common_art) = b.common_art.as_deref().filter(|s| !s.is_empty())
                {
                    let raw_el = it
                        .element
                        .as_deref()
                        .or_else(|| it.extras.get("el").and_then(Value::as_str))
                        .unwrap_or("")
                        .trim()
                        .to_ascii_lowercase();
                    let eng_el = meta
                        .scope_el
                        .get(&raw_el)
                        .map_or(raw_el.as_str(), String::as_str);
                    acc.add_art(meta, common_art, tag_bit_of(eng_el));
                }
                if (b.common_ward.is_some() || b.common_ward_obj.is_some())
                    && matches!(
                        b.roles.first().map(String::as_str),
                        Some("body_gear" | "ward_gear")
                    )
                {
                    acc.has_ward = true;
                }
            }
        }
    }
    worn_named
}

fn scan_active_sets(
    acc: &mut ProfileAccum,
    worn_named: &[String],
    gd: &GameData,
    meta: &AllocLibMeta,
) -> bool {
    if worn_named.len() < 2 || gd.items_sets.sets.is_empty() {
        return false;
    }
    let min_pcs = gd.items_sets.set_bonus_min_pieces.max(2);
    let mut has_active_set = false;
    for (_, _, sd) in gd.items_sets.sets.iter() {
        let matched_n = sd
            .pieces
            .iter()
            .filter(|pc| worn_named.iter().any(|wn| wn == *pc))
            .count() as u32;
        if matched_n < min_pcs {
            continue;
        }
        has_active_set = true;
        for bn in &sd.bonuses {
            if matched_n >= bn.pieces {
                if let Some(ef) = bn.fields.get("effect") {
                    acc.add_eff_dataval(meta, ef);
                }
                for bm in &bn.mods {
                    acc.scan_mod_line(&bm.stat, bm.value, &bm.scope);
                }
            }
        }
    }
    has_active_set
}

fn pack_alloc_profile(
    mut pflags: u64,
    acc: &ProfileAccum,
    person: &PersonRecord,
    has_active_set: bool,
) -> AllocProfile {
    let mut active_tags = acc.active_tags;
    let mut dmg_tags = acc.dmg_tags;
    let mut conv_el_bits = 0_u32;
    if acc.has_phys_art && !acc.conv_phys_to_el.is_empty() {
        for (tgt_k, &val) in acc.conv_phys_to_el.iter() {
            if val >= 15.0 - 1e-9 {
                let tb_c = tag_bit_of(tgt_k);
                conv_el_bits |= tb_c;
                active_tags |= tb_c;
                if acc.has_phys_dmg_art {
                    dmg_tags |= tb_c;
                }
            }
        }
    }
    pflags |= acc.closed_flags;
    for (af, pf) in [
        (AF_SUMMON, PROF_HAS_COMPANION),
        (AF_HEAL, PROF_HAS_HEAL),
        (AF_CURSE, PROF_HAS_CURSE),
        (AF_STATUS, PROF_HAS_STATUS),
        (AF_WARD, PROF_HAS_WARD),
        (AF_HP_COST, PROF_KS_HAS_HP_COST),
        (AF_EXPOSED, PROF_KS_HAS_EXPOSED),
        (AF_BURN, PROF_KS_HAS_BURN),
        (AF_WOOD_BUFF, PROF_KS_HAS_WOOD_BUFF),
        (AF_WOOD_DEBUFF, PROF_KS_HAS_WOOD_DEBUFF),
        (AF_WATER_BUFF, PROF_KS_HAS_WATER_BUFF),
        (AF_WATER_BUFF | AF_WATER_DEBUFF, PROF_KS_HAS_WATER_STACK),
        (AF_ICE, PROF_KS_HAS_ICE),
        (AF_TALISMAN, PROF_KS_HAS_TALISMAN),
        (AF_SONG, PROF_KS_HAS_SONG),
    ] {
        if (acc.agg_af & af) != 0 {
            pflags |= pf;
        }
    }
    if acc.art_count > 0 {
        pflags |= PROF_HAS_BUILD_ARTS;
    }
    if acc.has_ward {
        pflags |= PROF_HAS_WARD;
    }
    if acc.has_reserve {
        pflags |= PROF_HAS_RESERVE;
    }
    if acc.has_shield_gear || acc.block_inv >= 10.0 {
        pflags |= PROF_KS_NO_BLOCK;
    }
    if acc.evade_inv >= 10.0 {
        pflags |= PROF_KS_NO_EVADE;
    }
    if acc.gear_count >= 3 {
        pflags |= PROF_KS_HEAVY_GEAR;
    }
    if acc.art_count > 0 && acc.sword_art_count == acc.art_count {
        pflags |= PROF_KS_ALL_SWORD;
    }
    if person.diagram.as_ref().is_some_and(|d| {
        !d.id.is_empty()
            || d.diagram_id.as_deref().is_some_and(|s| !s.is_empty())
            || !d.placement.is_empty()
            || !d.slots.is_empty()
    }) {
        pflags |= PROF_KS_HAS_FORMATION;
    }
    let dan_lv = person
        .skills
        .as_ref()
        .and_then(|sk| sk.get("dan_dao"))
        .map_or(0, |e| e.level);
    if (active_tags & TAG_PILL) != 0 || dan_lv >= 5 {
        pflags |= PROF_KS_HAS_PILL;
    }
    if has_active_set {
        pflags |= PROF_KS_HAS_SET;
    }
    if acc.heal_art_count >= 2 {
        pflags |= PROF_KS_HEAVY_HEAL;
    }
    if acc.art_count > 4 {
        pflags |= PROF_KS_MANY_ARTS;
    }
    let art_entries = acc
        .art_entries
        .iter()
        .map(|&(mask, is_damaging, is_phys)| ProfArtEntry {
            mask: mask | if is_phys { conv_el_bits } else { 0 },
            is_damaging,
        })
        .collect();
    AllocProfile {
        flags: pflags,
        active_tags,
        dmg_tags,
        art_els: acc.art_els,
        art_entries,
    }
}

fn json_str_list(val: Option<&Value>) -> Vec<String> {
    val.and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn dataval_str_list(val: Option<&DataVal>) -> Vec<String> {
    val.and_then(DataVal::as_list)
        .map(|arr| {
            arr.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}
