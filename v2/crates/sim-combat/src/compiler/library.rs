//! Immutable pre-compiled combat library (`build_compiler.hpp::unpack_library`).
//!
//! Compiles all `6,051` effects (explicitly marking all `633` `not_run: true` entries
//! as [`CompiledEffect::Inert`]), `668` arts, `754` items, and `173` sets directly
//! from [`GameData`].

use serde_json::{Map, Value};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData};

use super::constants::{data_val_to_json, unpack_prep_choices_map};
use super::index_of_name;
use super::library_load::{load_arts, load_effects, load_items};
use super::library_tables::load_sets;
pub use super::library_tables::parse_lib_ward;
use super::vocab::{parse_event_id, parse_mod_key};
use crate::types::{
    ActionDef, ArtDef, Constants, CounterDef, CtxKind, EffectDef, EventId, FilterDef, MAXDT, MAXEL,
    ModKV, ModKeyId, PrepChoiceSpec, Profile, StateDef, VerbId, WardModel, fnv1a_64_nz,
    life_key_hash,
};

/// Passive modifier spec from `CHARACTER_MODS.passive`.
#[derive(Debug, Clone, Copy)]
pub struct PassiveModSpec {
    pub mk: ModKeyId,
    pub factor: f64,
    pub is_ctx: bool,
}

/// Static stat line kind from `CHARACTER_MODS.static`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StaticModKind {
    KhiHuyet,
    LinhLuc,
    BodyShield,
    Defense,
    WardEff,
    ThanThuc,
    StackEff,
    StackDur,
    LifeSkill,
}

/// Parsed static modifier line.
#[derive(Debug, Clone, Copy)]
pub struct StaticModLine {
    pub kind: StaticModKind,
    pub val: f64,
    pub el_idx: usize,
    pub kind_idx: usize,
    pub life_key: i32,
}

/// Pre-parsed extra ward definition from an item or build.
#[derive(Debug, Default, Clone)]
pub struct LibWard {
    pub has_fields: bool,
    pub own_slot: bool,
    pub model: WardModel,
    pub payload: [f64; MAXDT],
    pub payload_all: f64,
    pub block: f64,
    pub shield: f64,
    pub has_cost: bool,
    pub cost: f64,
    pub drain_base: f64,
    pub reserve: f64,
    pub cooldown: f64,
    pub up: f64,
    pub evade: f64,
}

/// Compiled effect record plus bool-mod positions (excluded from count scaling).
#[derive(Debug, Clone)]
pub struct LibEffectRecord {
    pub def: EffectDef,
    pub fixed: bool,
    pub bool_mod_pos: Vec<(usize, usize)>,
}

/// Count scaling descriptor on a library effect.
#[derive(Debug, Default, Clone)]
pub struct LibCountSpec {
    pub has_of: bool,
    pub of: String,
    pub has_cap: bool,
    pub cap: f64,
    pub has_exact: bool,
    pub exact_val: f64,
    pub has_role: bool,
    pub role: String,
    pub art_tag: String,
    pub minus: i32,
}

/// Compile-time `art_tag_grant` rule.
#[derive(Debug, Clone)]
pub struct ArtTagGrantRule {
    pub if_tag_id: i32,
    pub if_element: i32,
    pub add_tags: Vec<i32>,
    pub also_element: i32,
}

use super::build_vows::CloseCombatRules;

/// Pre-compiled executable body of one library effect.
#[derive(Debug, Default, Clone)]
pub struct LibEffectBody {
    pub lines_static: Vec<StaticModLine>,
    pub lines_passive: Option<Box<EffectDef>>,
    pub pool_more_body: f64,
    pub pool_more_qi: f64,
    pub stack_alias: Vec<(usize, Vec<usize>)>,
    pub no_ward: bool,
    pub diagram_always: bool,
    pub only_tag: i32,
    pub count_spec: Option<Box<LibCountSpec>>,
    pub records: Vec<LibEffectRecord>,
    pub counters: Vec<CounterDef>,
    pub states: Vec<(StateDef, bool)>,
    pub static_lines: Vec<StaticModLine>,
    pub reserve: f64,
    pub is_pptb: bool,
    pub is_sky_array: bool,
    pub free_slots: Option<Box<OrdMap<String, i32>>>,
    pub free_slots_min_cd: f64,
    pub body_as_l3: bool,
    pub unscoped_to_scope: f64,
    pub carried_ground: bool,
    pub disable_full_set: bool,
    pub art_tag_grants: Vec<ArtTagGrantRule>,
    pub close_rules: Option<Box<CloseCombatRules>>,
}

/// Compiled combat effect classification: `not_run: true` entries strictly compile to [`Self::Inert`].
#[derive(Debug, Clone)]
pub enum CompiledEffect {
    Inert,
    Active(Box<LibEffectBody>),
}

/// Pre-compiled library art entry.
#[derive(Debug, Clone)]
pub struct LibArtEntry {
    pub art: ArtDef,
    pub raw_c_art: f64,
    pub raw_cost_share: f64,
    pub req_root_has: Vec<i32>,
    pub req_root_lacks: Vec<i32>,
    pub effects: Vec<EffectDef>,
    pub counters: Vec<CounterDef>,
    pub states: Vec<(StateDef, bool)>,
}

/// Pre-compiled library item entry.
#[derive(Debug, Default, Clone)]
pub struct LibItemEntry {
    pub role: String,
    pub art_tags: Vec<Vec<String>>,
    pub static_lines: Vec<StaticModLine>,
    pub passive: Option<EffectDef>,
    pub wards: Vec<LibWard>,
    pub reserve_total: f64,
    pub reserve_static_lines: Vec<StaticModLine>,
    pub reserve_passives: Vec<EffectDef>,
    pub effect_shorts: Vec<String>,
    pub effect_shorts_lower: Vec<String>,
}

/// Pre-compiled set bonus entry.
#[derive(Debug, Default, Clone)]
pub struct LibSetBonus {
    pub pieces: i32,
    pub has_pieces: bool,
    pub static_lines: Vec<StaticModLine>,
    pub passive: Option<EffectDef>,
    pub inline_record: Option<EffectDef>,
    pub effect_short: Option<String>,
}

/// Pre-compiled equipment set entry.
#[derive(Debug, Default, Clone)]
pub struct LibSetEntry {
    pub id: String,
    pub pieces: Vec<String>,
    pub bonuses: Vec<LibSetBonus>,
}

/// Immutable compiled combat library built once from [`GameData`].
#[derive(Debug, Default, Clone)]
pub struct LibraryData {
    pub typical_ws: Vec<f64>,
    pub typical_block: Vec<f64>,
    pub w_ref: f64,
    pub drain_44: f64,
    pub common_ward: f64,
    pub layer_caps: [f64; 5],
    pub l1_soft: [f64; 2],
    pub defence_layer_caps: [f64; 4],
    pub crit_chance_cap: f64,
    pub crit_mult_cap: f64,
    pub slots_by_realm: Vec<i32>,
    pub ward_slots_by_realm: Vec<i32>,
    pub ward_slot_sense_step: f64,
    pub cost_scale: f64,
    pub file_crit: [f64; 2],
    pub file_cost_share: f64,
    pub file_cooldown: f64,
    pub file_n_body: f64,
    pub file_n_qi: f64,
    pub file_ward_layers: [f64; 4],
    pub file_body_layers: [f64; 4],
    pub file_drain_base: f64,
    pub file_ws_floor: f64,
    pub file_l1_floor: f64,
    pub file_reserved_cap: f64,
    pub purity_stack_power: f64,
    pub water_ice_share: f64,
    pub body_as_l3_pts: Vec<f64>,
    pub carried_ground_shares: [f64; 3],
    pub node_cost_min_pct: f64,
    pub set_bonus_min_pieces: i32,
    pub prep_choices: OrdMap<String, PrepChoiceSpec>,
    pub build_defaults: Profile,
    pub passive_mods: OrdMap<String, PassiveModSpec>,
    pub static_mods: OrdMap<String, StaticModKind>,
    pub out_of_fight: Vec<String>,
    pub scope_element: OrdMap<String, i32>,
    pub scope_dtype: OrdMap<String, i32>,
    pub event_alias: OrdMap<String, EventId>,
    pub base_element_mask: u32,
    pub arts: OrdMap<String, LibArtEntry>,
    pub items: OrdMap<String, LibItemEntry>,
    pub effects: OrdMap<String, CompiledEffect>,
    pub sets: Vec<LibSetEntry>,
}

pub(super) fn compute_offence_m(
    x: &[f64; 5],
    layer_caps: &[f64; 5],
    l1_soft: &[f64; 2],
    file_l1_floor: f64,
) -> f64 {
    let x1 = x[0].max(file_l1_floor);
    let x1e = if x1 <= l1_soft[0] {
        x1
    } else {
        l1_soft[0] + l1_soft[1] * (x1 - l1_soft[0])
    };
    let mut m = 1.0 + x1e.min(layer_caps[0]) / 100.0;
    for i in 1..5 {
        m *= 1.0 + x[i].max(0.0).min(layer_caps[i]) / 100.0;
    }
    m
}

impl LibraryData {
    /// Computes the 5-layer offence multiplier matching `build_compiler.hpp::offence_m`.
    #[must_use]
    pub fn offence_m(&self, x: &[f64; 5]) -> f64 {
        compute_offence_m(x, &self.layer_caps, &self.l1_soft, self.file_l1_floor)
    }

    /// Computes the 4-layer defence multiplier matching `build_compiler.hpp::defence_layers`.
    #[must_use]
    pub fn defence_layers(&self, y: &[f64; 4]) -> f64 {
        let mut m = 1.0;
        for i in 0..4 {
            m *= 1.0 + y[i].max(0.0).min(self.defence_layer_caps[i]) / 100.0;
        }
        m
    }
}

/// Compiles [`LibraryData`] from [`GameData`].
pub fn compile_library(k: &mut Constants, gd: &GameData) -> Result<LibraryData, String> {
    let mut lib = LibraryData {
        typical_ws: vec![30.8, 37.9, 47.9, 62.5, 84.1],
        typical_block: vec![15.0, 15.7, 16.4, 17.7, 19.2],
        w_ref: 2.587,
        drain_44: 0.2,
        common_ward: 342.5,
        layer_caps: [400.0, 300.0, 250.0, 150.0, 100.0],
        l1_soft: [200.0, 0.5],
        defence_layer_caps: [300.0, 250.0, 150.0, 100.0],
        crit_chance_cap: 0.5,
        crit_mult_cap: 3.0,
        slots_by_realm: vec![3, 4, 5, 6, 7],
        ward_slots_by_realm: vec![1, 1, 2, 3, 4],
        ward_slot_sense_step: 1.75,
        cost_scale: 0.5,
        file_crit: [0.15, 1.7],
        file_cost_share: 0.05,
        file_cooldown: 3.0,
        file_n_body: 1.0883,
        file_n_qi: 1.053,
        file_ward_layers: [40.0, 40.0, 20.0, 10.0],
        file_body_layers: [0.0; 4],
        file_drain_base: 0.328,
        file_ws_floor: 0.1,
        file_l1_floor: -90.0,
        file_reserved_cap: 0.9,
        purity_stack_power: k.purity_stack_power,
        water_ice_share: k.water_ice_share,
        body_as_l3_pts: k.body_as_l3_pts.clone(),
        carried_ground_shares: k.carried_ground_shares,
        node_cost_min_pct: gd
            .crafting_diagrams
            .config
            .get("node_cost_min_pct")
            .and_then(DataVal::as_f64)
            .unwrap_or(-50.0),
        set_bonus_min_pieces: gd.items_sets.set_bonus_min_pieces as i32,
        ..LibraryData::default()
    };

    for (ak, av) in gd.combat_engine.event_alias.iter() {
        if let Some(ev) = parse_event_id(av) {
            lib.event_alias.insert(ak.clone(), ev);
        }
    }
    let mut pc_map = Map::new();
    for (pid, pdef) in gd.combat_engine.prep_choices.iter() {
        let mut inner = Map::new();
        for (fk, fv) in pdef.fields.iter() {
            inner.insert(fk.clone(), data_val_to_json(fv));
        }
        pc_map.insert(pid.clone(), Value::Object(inner));
    }
    unpack_prep_choices_map(&Value::Object(pc_map), &mut lib.prep_choices)?;
    load_character_mods(k, gd, &mut lib)?;
    load_library_constants(gd, &mut lib)?;

    for el_name in ["fire", "water", "earth", "metal", "wood"] {
        let ei = index_of_name(&k.el_names, el_name);
        if (0..32).contains(&ei) {
            lib.base_element_mask |= 1_u32 << (ei as u32);
        }
    }
    load_arts(k, gd, &mut lib)?;
    load_items(k, gd, &mut lib)?;
    load_effects(k, gd, &mut lib)?;
    load_sets(k, gd, &mut lib)?;
    lib.shrink_to_fit();
    k.shrink_to_fit();
    Ok(lib)
}

fn load_character_mods(k: &Constants, gd: &GameData, lib: &mut LibraryData) -> Result<(), String> {
    let cm = &gd.combat_engine.character_mods;
    let mut ctx_mods: Vec<String> = Vec::new();
    if let Some(DataVal::List(items)) = cm.get("ctx_mods") {
        for it in items {
            if let Some(s) = it.as_str() {
                ctx_mods.push(s.to_owned());
            }
        }
    }
    if let Some(DataVal::List(items)) = cm.get("out_of_fight") {
        for it in items {
            if let Some(s) = it.as_str() {
                lib.out_of_fight.push(s.to_owned());
            }
        }
    }
    if let Some(DataVal::List(items)) = cm.get("static") {
        for it in items {
            if let Some(s) = it.as_str() {
                let kind = match s {
                    "khi_huyet_pct" => Some(StaticModKind::KhiHuyet),
                    "linh_luc_pct" => Some(StaticModKind::LinhLuc),
                    "body_shield_pct" => Some(StaticModKind::BodyShield),
                    "defense_pct" => Some(StaticModKind::Defense),
                    "ward_efficiency_pct" => Some(StaticModKind::WardEff),
                    "than_thuc_pct" => Some(StaticModKind::ThanThuc),
                    "stack_effect_pct" => Some(StaticModKind::StackEff),
                    "stack_duration_pct" => Some(StaticModKind::StackDur),
                    _ => None,
                };
                if let Some(sk) = kind {
                    lib.static_mods.insert(s.to_owned(), sk);
                }
            }
        }
    }
    if let Some(DataVal::Map(m)) = cm.get("scope_element") {
        for (sk, sv) in m.iter() {
            if let Some(s) = sv.as_str() {
                let ei = index_of_name(&k.el_names, s);
                if ei >= 0 {
                    lib.scope_element.insert(sk.clone(), ei);
                }
            }
        }
    }
    if let Some(DataVal::Map(m)) = cm.get("scope_dtype") {
        for (sk, sv) in m.iter() {
            if let Some(s) = sv.as_str() {
                let di = index_of_name(&k.dt_names, s);
                if di >= 0 {
                    lib.scope_dtype.insert(sk.clone(), di);
                }
            }
        }
    }
    if let Some(DataVal::Map(m)) = cm.get("passive") {
        for (pk, pv) in m.iter() {
            if let Some(list) = pv.as_list()
                && list.len() >= 2
                && let (Some(mks), Some(factor)) = (list[0].as_str(), list[1].as_f64())
            {
                let mk = parse_mod_key(mks)
                    .ok_or_else(|| format!("CHARACTER_MODS.passive unknown: {mks}"))?;
                lib.passive_mods.insert(
                    pk.clone(),
                    PassiveModSpec {
                        mk,
                        factor,
                        is_ctx: ctx_mods.iter().any(|c| c == mks),
                    },
                );
            }
        }
    }
    Ok(())
}

fn load_library_constants(gd: &GameData, lib: &mut LibraryData) -> Result<(), String> {
    let meta = &gd.combat_library_meta;
    let c = &meta.constants;
    let get_f = |m: &sim_core::OrdMap<String, DataVal>, key: &str, d: f64| {
        m.get(key).and_then(DataVal::as_f64).unwrap_or(d)
    };
    let get_fv = |m: &sim_core::OrdMap<String, DataVal>, key: &str| -> Vec<f64> {
        m.get(key)
            .and_then(DataVal::as_list)
            .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
            .unwrap_or_default()
    };
    let get_iv = |m: &sim_core::OrdMap<String, DataVal>, key: &str| -> Vec<i32> {
        m.get(key)
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_f64)
                    .map(|x| x as i32)
                    .collect()
            })
            .unwrap_or_default()
    };
    let tws = get_fv(c, "typical_ws");
    if !tws.is_empty() {
        lib.typical_ws = tws;
    }
    let tbl = get_fv(c, "typical_block");
    if !tbl.is_empty() {
        lib.typical_block = tbl;
    }
    lib.w_ref = get_f(c, "w_ref", 2.587);
    lib.drain_44 = get_f(c, "drain_44", 0.2);
    lib.common_ward = get_f(c, "common_ward", 342.5);
    let lc = get_fv(c, "layer_caps");
    if lc.len() == 5 {
        lib.layer_caps = [lc[0], lc[1], lc[2], lc[3], lc[4]];
    }
    let l1s = get_fv(c, "l1_soft");
    if l1s.len() == 2 {
        lib.l1_soft = [l1s[0], l1s[1]];
    }
    let dlc = get_fv(c, "defence_layer_caps");
    if dlc.len() == 4 {
        lib.defence_layer_caps = [dlc[0], dlc[1], dlc[2], dlc[3]];
    }
    lib.crit_chance_cap = get_f(c, "crit_chance_cap", 0.5);
    lib.crit_mult_cap = get_f(c, "crit_mult_cap", 3.0);
    let sbr = get_iv(c, "slots_by_realm");
    if !sbr.is_empty() {
        lib.slots_by_realm = sbr;
    }
    let wsbr = get_iv(c, "ward_slots_by_realm");
    if !wsbr.is_empty() {
        lib.ward_slots_by_realm = wsbr;
    }
    lib.ward_slot_sense_step = get_f(c, "ward_slot_sense_step", 1.75);
    lib.cost_scale = get_f(c, "cost_scale", 0.5);
    for (name, val) in [
        ("w_ref", lib.w_ref),
        ("drain_44", lib.drain_44),
        ("cost_scale", lib.cost_scale),
        ("ward_slot_sense_step", lib.ward_slot_sense_step),
    ] {
        if !val.is_finite() || val <= 0.0 {
            return Err(format!(
                "combat_library.constants.{name} must be finite and > 0 (got {val})"
            ));
        }
    }

    let fd = &meta.file_defaults;
    let fc = get_fv(fd, "crit");
    if fc.len() == 2 {
        lib.file_crit = [fc[0], fc[1]];
    }
    lib.file_cost_share = get_f(fd, "cost_share", 0.05);
    lib.file_cooldown = get_f(fd, "cooldown", 3.0);
    lib.file_n_body = get_f(fd, "n_body", 1.0883);
    lib.file_n_qi = get_f(fd, "n_qi", 1.053);
    let fwl = get_fv(fd, "ward_layers");
    if fwl.len() == 4 {
        lib.file_ward_layers = [fwl[0], fwl[1], fwl[2], fwl[3]];
    }
    let fbl = get_fv(fd, "body_layers");
    if fbl.len() == 4 {
        lib.file_body_layers = [fbl[0], fbl[1], fbl[2], fbl[3]];
    }
    lib.file_drain_base = get_f(fd, "drain_base", 0.328);
    lib.file_ws_floor = get_f(fd, "ws_floor", 0.1);
    lib.file_l1_floor = get_f(fd, "l1_floor", -90.0);
    lib.file_reserved_cap = get_f(fd, "reserved_cap", 0.9);

    let bd = &meta.build_defaults;
    lib.build_defaults = Profile {
        realm: get_f(bd, "realm", 0.0) as usize,
        m: get_f(bd, "M", 3.273),
        crit: get_f(bd, "crit", 0.15),
        crit_mult: get_f(bd, "crit_mult", 1.7),
        evade: get_f(bd, "evade", 0.0),
        acc: get_f(bd, "acc", 0.0),
        n_body: get_f(bd, "n_body", 1.0883),
        n_qi: get_f(bd, "n_qi", 1.053),
        ward_pts: get_f(bd, "ward_pts", 448.0),
        drain: get_f(bd, "drain", 0.959),
        block: get_f(bd, "block", 15.0),
        regen_bonus: get_f(bd, "regen_bonus", 0.0),
        hregen: get_f(bd, "hregen", 0.0),
        cost_red: get_f(bd, "cost_red", 0.0),
        gain_on_hit: get_f(bd, "gain_on_hit", 0.0),
        leech_qi: get_f(bd, "leech_qi", 0.0),
        leech_hp: get_f(bd, "leech_hp", 0.0),
        hp_pay: get_f(bd, "hp_pay", 0.0),
        healing: get_f(bd, "healing", 0.0),
        cleanse_pulse: get_f(bd, "cleanse_pulse", 0.0) as i32,
        cleanse_cost: get_f(bd, "cleanse_cost", 0.0),
        cleanse_share: get_f(bd, "cleanse_share", 0.0),
        art_speed_pct: get_f(bd, "art_speed_pct", 0.0),
        basic_speed_pct: get_f(bd, "basic_speed_pct", 0.0),
        opening_haste_pct: get_f(bd, "opening_haste_pct", 0.0),
        basic_coef_add: get_f(bd, "basic_coef_add", 0.0),
        ward_layer: get_f(bd, "ward_layer", 1.0),
        body_pts: get_f(bd, "body_pts", 0.0),
        body_block: get_f(bd, "body_block", 0.0),
        bs_mult: get_f(bd, "bs_mult", 1.0),
        body_shield: get_f(bd, "body_shield", 0.0),
        divine_sense: get_f(bd, "divine_sense", 1.0),
        soul_res: get_f(bd, "soul_res", 0.0),
        x_soul: get_f(bd, "x_soul", 0.0),
        tam_ma: get_f(bd, "tam_ma", 0.0),
        timer_resist: get_f(bd, "timer_resist", 0.0),
        ward_bill_pct: get_f(bd, "ward_bill_pct", 0.0),
        refusals: get_f(bd, "refusals", 1.0) as i32,
        boss: bd.get("boss").and_then(DataVal::as_bool).unwrap_or(false),
        reserved: get_f(bd, "reserved", 0.0),
        stage_mult: get_f(bd, "stage_mult", 1.0),
        ..Profile::default()
    };
    Ok(())
}

/// Parses modifier lines JSON array into `(static_lines, optional_always_passive)`.
pub fn parse_modifier_lines(
    k: &Constants,
    lib: &LibraryData,
    lines_arr: &Value,
    effect_id: &str,
) -> Result<(Vec<StaticModLine>, Option<EffectDef>), String> {
    let Some(items) = lines_arr.as_array() else {
        return Ok((Vec::new(), None));
    };
    let mut owned: Vec<(&str, f64, Vec<String>)> = Vec::with_capacity(items.len());
    for ln in items {
        let Some(key) = ln.get("key").and_then(Value::as_str) else {
            continue;
        };
        let val = ln.get("value").and_then(Value::as_f64).unwrap_or(0.0);
        let scope: Vec<String> = ln
            .get("scope")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        owned.push((key, val, scope));
    }
    parse_modifier_lines_iter(
        k,
        lib,
        owned
            .iter()
            .map(|(key, val, sc)| (*key, *val, sc.as_slice())),
        effect_id,
    )
}

/// Zero-JSON modifier line parser used by [`load_items`] and [`load_effects`].
pub(super) fn parse_modifier_lines_iter<'a>(
    k: &Constants,
    lib: &LibraryData,
    lines: impl Iterator<Item = (&'a str, f64, &'a [String])>,
    effect_id: &str,
) -> Result<(Vec<StaticModLine>, Option<EffectDef>), String> {
    let mut statics = Vec::new();
    let mut passive_acts = Vec::new();
    for (key, val, scope) in lines {
        if let Some(&sk) = lib.static_mods.get(key) {
            let (mut el_idx, mut kind_idx) = (MAXEL, 2usize);
            if matches!(sk, StaticModKind::StackEff | StaticModKind::StackDur) {
                for t in scope {
                    if let Some(&ei) = lib.scope_element.get(t)
                        && el_idx == MAXEL
                    {
                        el_idx = ei as usize;
                    } else if t == "buff" && kind_idx == 2 {
                        kind_idx = 0;
                    } else if t == "debuff" && kind_idx == 2 {
                        kind_idx = 1;
                    }
                }
            }
            statics.push(StaticModLine {
                kind: sk,
                val,
                el_idx,
                kind_idx,
                life_key: 0,
            });
            continue;
        }
        if lib.out_of_fight.iter().any(|x| x == key) {
            if matches!(
                key,
                "travel_speed_pct"
                    | "pill_effect_pct"
                    | "herb_growth_pct"
                    | "alchemy_success"
                    | "refining_success"
                    | "dan_doc_resist_pct"
            ) {
                statics.push(StaticModLine {
                    kind: StaticModKind::LifeSkill,
                    val,
                    el_idx: MAXEL,
                    kind_idx: 2,
                    life_key: life_key_hash(&format!("skill.{key}")),
                });
            }
            continue;
        }
        let Some(spec) = lib.passive_mods.get(key) else {
            continue;
        };
        let mv = val * spec.factor;
        if spec.mk == ModKeyId::CostRed && mv.abs() > 1.0 {
            return Err(format!(
                "passive {effect_id}: cost_red out of range (> 1.0)"
            ));
        }
        let mut act = ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: spec.mk,
                val: mv,
            }],
            ..ActionDef::default()
        };
        if spec.mk == ModKeyId::NextArtCost {
            act.has_next_art_cost = true;
            act.next_art_cost = mv;
        } else if spec.mk == ModKeyId::SoulReflect {
            act.has_soul_reflect = true;
            act.soul_reflect = mv;
        } else if spec.mk == ModKeyId::CurseReflect {
            act.has_curse_reflect = true;
            act.curse_reflect = mv;
        }
        if !scope.is_empty() && spec.is_ctx {
            apply_scope_to_filters(k, lib, spec.mk, scope, act.mod_filt_mut());
        }
        passive_acts.push(act);
    }
    let passive = (!passive_acts.is_empty()).then(|| EffectDef {
        id: effect_id.to_owned(),
        id_hash: fnv1a_64_nz(effect_id),
        on: EventId::Always,
        actions: passive_acts,
        ..EffectDef::default()
    });
    Ok((statics, passive))
}

pub(super) fn apply_scope_to_filters(
    k: &Constants,
    lib: &LibraryData,
    mk: ModKeyId,
    scope: &[String],
    f1: &mut FilterDef,
) {
    for tag in scope {
        if let Some(&ei) = lib.scope_element.get(tag) {
            f1.has_element = true;
            f1.element = ei;
            f1.has_any = true;
        } else if let Some(&di) = lib.scope_dtype.get(tag) {
            f1.has_dtype = true;
            f1.dtype = di;
            f1.has_any = true;
        } else if (tag == "buff" || tag == "debuff") && mk == ModKeyId::StackGrant {
            f1.has_kind = true;
            f1.kind = if tag == "buff" {
                CtxKind::Buff
            } else {
                CtxKind::Debuff
            };
            f1.has_any = true;
        } else {
            let tid = k.intern_tag(tag);
            f1.has_tags = true;
            f1.has_any = true;
            f1.tags.push(tid);
        }
    }
}
