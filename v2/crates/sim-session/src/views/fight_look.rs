//! Populates `FighterLookDto` with Living Fighters metadata (cast key, beast/tribulation IDs,
//! D7 player preset, weapon category, braided spirit-root elements, primary ward look hint,
//! and E12/E14/E16 pre-fight combat telegraph hints).

#[path = "fight_look_telemetry.rs"]
mod telemetry;

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::FighterLookDto;
use sim_combat::types::{Constants, LogRow, Profile, SideEnd};
use sim_core::{ItemId, OrdMap};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::character::than_thuc;
use sim_rules::cultivation::ladder::rating_power_number;
use sim_state::{WorldDb, parse_prefixed_id};

use self::telemetry::{compute_side_telemetry, finite_nonneg};

use crate::lifecycle_new_game::{auto_match_d7_player_preset, lookup_d7_player_preset};
use crate::views::character_preflight::resolve_fighter_telegraphs;
use crate::views::fight::fight_compile::fight_compile_extra::resolve_tech_template;
use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet};
use crate::views::portraits::{is_verified_beast_portrait_key, resolve_portrait_path_with_data};
use crate::views::{
    equipped_slot_map, extract_root_state, humanize_stat_or_art_label, item_template_id,
    primary_element, sect_name,
};

/// Bundled optional fight-log and profile inputs for [`build_fighter_look_with_ctx`].
pub(crate) struct FighterLookBuildCtx<'a> {
    pub db: &'a WorldDb,
    pub gd: Option<&'a GameData>,
    pub tribulation_boss_id: Option<&'a str>,
    pub profile_ctx: Option<(&'a Profile, &'a Constants)>,
    pub log: &'a [LogRow],
}

/// Builds a [`FighterLookDto`] with full per-side telemetry (`body_shield_max`, `body_shield_soaked`,
/// `ward_shield_soaked`, per-side fatigue attribution, `first_qi_dry_ms`, and `missed_casts_by_reason`).
#[must_use]
pub(crate) fn build_fighter_look_with_ctx(
    side: &str,
    p: &PersonRecord,
    end: &SideEnd,
    ctx: FighterLookBuildCtx<'_>,
) -> FighterLookDto {
    let FighterLookBuildCtx {
        db,
        gd,
        tribulation_boss_id,
        profile_ctx,
        log,
    } = ctx;
    let portrait_path = resolve_portrait_path_with_data(p, db, gd);
    let cast_key = non_empty_trimmed(p.cast_key.as_deref());
    let gender = normalize_gender(p.gender.as_deref());
    let species = non_empty_trimmed(p.species.as_deref());
    let (is_tribulation, boss_id) =
        resolve_boss_and_tribulation(p, portrait_path.as_deref(), tribulation_boss_id);
    let fighter_preset = resolve_fighter_preset(p);
    let weapon_type = resolve_weapon_type(p, db, gd);
    let root_elements = Some(resolve_root_elements(p));
    let ward_style_hint = resolve_ward_style_hint(p, db, gd);
    let telegraphs = resolve_fighter_telegraphs(p, db, gd);
    let dossier = resolve_fighter_dossier(p, db, gd, profile_ctx);
    let side_tel = compute_side_telemetry(
        side,
        end,
        log,
        profile_ctx.map(|(pr, _)| pr),
        dossier.body_shield_share,
    );

    FighterLookDto {
        side: side.to_owned(),
        person_id: (!p.id.is_empty()).then(|| p.id.clone()),
        name: if p.name.is_empty() {
            p.id.clone()
        } else {
            p.name.clone()
        },
        realm_index: p.realm_index as i32,
        portrait_path,
        element: primary_element(p),
        hp_max: end.hp_max,
        qi_max: end.qi_max,
        hp_end: end.hp,
        qi_end: end.qi,
        dealt: end.dealt,
        healed: end.healed,
        ward_paid: end.ward_paid,
        down: end.down,
        fled: end.fled,
        cast_key,
        gender,
        is_beast: Some(p.is_beast),
        species,
        boss_id,
        is_tribulation: Some(is_tribulation),
        is_player: Some(p.is_player),
        fighter_preset,
        weapon_type,
        root_elements,
        ward_style_hint,
        death_refusal_source: telegraphs.death_refusal_source,
        threshold_notches: telegraphs.threshold_notches,
        has_dipper: Some(telegraphs.has_dipper),
        has_soul_art: Some(telegraphs.has_soul_art),
        ward_intents: telegraphs.ward_intents,
        sect_name: dossier.sect_name,
        primary_way_name: dossier.primary_way_name,
        combat_power: dossier.combat_power,
        block_val: dossier.block_val,
        evade_rate: dossier.evade_rate,
        crit_rate: dossier.crit_rate,
        divine_sense: dossier.divine_sense,
        atk_rating: dossier.atk_rating,
        speed_rating: dossier.speed_rating,
        soul_res: dossier.soul_res,
        resistances: (!dossier.resistances.is_empty()).then_some(dossier.resistances),
        techniques: (!dossier.techniques.is_empty()).then_some(dossier.techniques),
        body_shield_max: side_tel.body_shield_max,
        body_shield_soaked: Some(side_tel.body_shield_soaked),
        ward_shield_soaked: Some(side_tel.ward_shield_soaked),
        fatigue_damage: Some(side_tel.fatigue_damage),
        first_fatigue_ms: side_tel.first_fatigue_ms,
        fatigue_ticks: Some(side_tel.fatigue_ticks),
        first_qi_dry_ms: side_tel.first_qi_dry_ms,
        missed_casts_by_reason: side_tel.missed_casts_by_reason,
    }
}

struct FighterDossier {
    sect_name: Option<String>,
    primary_way_name: Option<String>,
    combat_power: Option<f64>,
    block_val: Option<f64>,
    evade_rate: Option<f64>,
    crit_rate: Option<f64>,
    divine_sense: Option<f64>,
    atk_rating: Option<f64>,
    speed_rating: Option<f64>,
    soul_res: Option<f64>,
    body_shield_share: Option<f64>,
    resistances: BTreeMap<String, f64>,
    techniques: Vec<String>,
}

fn resolve_fighter_dossier(
    p: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    profile_ctx: Option<(&Profile, &Constants)>,
) -> FighterDossier {
    let sect = sect_name(db, p.sect_id.as_deref());
    let primary_way_id = p
        .ways_unlocked
        .as_ref()
        .and_then(|v| {
            v.as_array()
                .and_then(|arr| arr.first())
                .and_then(Value::as_str)
                .or_else(|| {
                    v.as_object()
                        .and_then(|m| m.keys().next().map(String::as_str))
                })
        })
        .or(p.avatar_way_id.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let primary_way_name = primary_way_id.map(|wid| {
        gd.and_then(|d| d.dao_ways.get_by_key(wid))
            .map(|w| w.name.as_str())
            .filter(|s| !s.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(wid))
    });
    let combat_power = db
        .ratings
        .get(&p.id)
        .filter(|r| r.state.as_deref() != Some("gone"))
        .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
        .map(|raw| gd.map_or(raw, |d| rating_power_number(d, raw) as f64))
        .or(p.power);

    let mut techniques = Vec::new();
    for tid in [p.main_tech.as_deref(), p.second_tech.as_deref()]
        .into_iter()
        .flatten()
        .chain(p.aux_tech.iter().map(String::as_str))
    {
        let clean = tid.trim();
        if clean.is_empty() {
            continue;
        }
        let tech = p.techniques.get(clean);
        let tpl = gd.and_then(|d| {
            tech.and_then(|t| resolve_tech_template(d, clean, t))
                .or_else(|| d.items_cong_phap.templates.get_by_key(clean))
        });
        let name = tech
            .and_then(|t| t.def.as_deref())
            .map(|d| d.name.as_str())
            .filter(|s| !s.is_empty())
            .or_else(|| tpl.map(|d| d.name.as_str()).filter(|s| !s.is_empty()))
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(clean));
        if !techniques.contains(&name) {
            techniques.push(name);
        }
    }

    if let Some((prof, k)) = profile_ctx {
        let mut resistances = BTreeMap::new();
        for (i, dt_name) in k.dt_names.iter().enumerate() {
            if i < prof.resist.len() && prof.resist[i].abs() > 1e-6 {
                resistances.insert(dt_name.clone(), prof.resist[i]);
            }
        }
        return FighterDossier {
            sect_name: sect,
            primary_way_name,
            combat_power,
            block_val: Some(prof.block),
            evade_rate: Some(prof.evade),
            crit_rate: Some(prof.crit),
            divine_sense: Some(prof.divine_sense),
            atk_rating: Some(prof.m),
            speed_rating: Some(prof.art_speed_pct),
            soul_res: Some(prof.soul_res),
            body_shield_share: Some(finite_nonneg(prof.body_shield)),
            resistances,
            techniques,
        };
    }

    let mut resistances = BTreeMap::new();
    let (
        block_val,
        evade_rate,
        crit_rate,
        divine_sense,
        atk_rating,
        speed_rating,
        soul_res,
        body_shield_share,
    ) = if let Some(data) = gd {
        let sh = build_full_sheet(p, db, data, CompileGraphs::default());
        for (stat_key, dt_key) in [
            ("phys_res_pct", "phys"),
            ("elem_res_pct", "elem"),
            ("fire_res_pct", "fire"),
            ("cold_res_pct", "cold"),
            ("lightning_res_pct", "lightning"),
            ("chaos_res_pct", "chaos"),
            ("soul_res_pct", "soul"),
        ] {
            let v = sh.total(stat_key);
            if v.abs() > 1e-6 {
                resistances.insert(dt_key.to_owned(), v);
            }
        }
        let tt = than_thuc(p, data, &sh).total;
        let blk_flat = sh.total("block_flat") + sh.total("block");
        let blk_val = if blk_flat.abs() > 1e-9 {
            blk_flat
        } else {
            sh.total("block_rating")
        };
        (
            Some(blk_val),
            Some((sh.total("evade_pct") + sh.total("dodge_pct")) / 100.0),
            Some((sh.total("crit_chance_pct") + sh.total("crit_pct")) / 100.0),
            Some(tt),
            Some(1.0 + sh.total("attack_pct") / 100.0),
            Some(sh.total("art_speed_pct") + sh.total("speed_pct")),
            Some(sh.total("soul_res_pct")),
            Some(finite_nonneg(sh.total("body_shield_pct") / 100.0)),
        )
    } else {
        (None, None, None, None, None, None, None, None)
    };

    FighterDossier {
        sect_name: sect,
        primary_way_name,
        combat_power,
        block_val,
        evade_rate,
        crit_rate,
        divine_sense,
        atk_rating,
        speed_rating,
        soul_res,
        body_shield_share,
        resistances,
        techniques,
    }
}

fn non_empty_trimmed(raw: Option<&str>) -> Option<String> {
    raw.map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn normalize_gender(raw: Option<&str>) -> Option<String> {
    let s = raw.map(str::trim).filter(|s| !s.is_empty())?;
    match s.to_ascii_lowercase().as_str() {
        "m" | "male" | "nam" => Some("male".to_owned()),
        "f" | "female" | "nu" | "nữ" => Some("female".to_owned()),
        _ => Some(s.to_owned()),
    }
}

fn portrait_stem_under<'a>(path: &'a str, dir: &str) -> Option<&'a str> {
    let norm = path
        .trim()
        .trim_start_matches("res://")
        .trim_start_matches('/');
    let rest = norm.strip_prefix("assets/portraits/")?;
    let stem = rest.strip_suffix(".webp")?;
    let key = stem.strip_prefix(dir)?;
    let base = key.strip_suffix("__p2").unwrap_or(key);
    (!base.is_empty()).then_some(base)
}

fn resolve_boss_and_tribulation(
    p: &PersonRecord,
    portrait_path: Option<&str>,
    tribulation_boss_id: Option<&str>,
) -> (bool, Option<String>) {
    let explicit_trib = non_empty_trimmed(tribulation_boss_id);
    let extra_trib = non_empty_trimmed(p.extras.get("tribulation_boss_id").and_then(Value::as_str));
    let extra_boss = non_empty_trimmed(p.extras.get("boss_id").and_then(Value::as_str));
    let portrait_trib = portrait_path
        .and_then(|pp| portrait_stem_under(pp, "tribulation/"))
        .map(str::to_owned);
    let id_is_tk = p.id.trim().starts_with("tk_");
    let cast_is_tk = p
        .cast_key
        .as_deref()
        .is_some_and(|k| k.trim().starts_with("tk_"));
    let extra_boss_is_tk = extra_boss.as_deref().is_some_and(|k| k.starts_with("tk_"));

    let is_trib = explicit_trib.is_some()
        || p.extras.get("is_tribulation").and_then(Value::as_bool) == Some(true)
        || extra_trib.is_some()
        || extra_boss_is_tk
        || portrait_trib.is_some()
        || cast_is_tk
        || id_is_tk;

    if is_trib {
        let boss = explicit_trib
            .or(extra_trib)
            .or_else(|| extra_boss_is_tk.then_some(extra_boss).flatten())
            .or(portrait_trib)
            .or_else(|| {
                cast_is_tk
                    .then(|| non_empty_trimmed(p.cast_key.as_deref()))
                    .flatten()
            })
            .or_else(|| id_is_tk.then(|| p.id.trim().to_owned()));
        return (true, boss);
    }

    if p.is_beast {
        let species = non_empty_trimmed(p.species.as_deref());
        let verified_species = species
            .as_deref()
            .filter(|s| is_verified_beast_portrait_key(s))
            .map(str::to_owned);
        let portrait_beast = portrait_path
            .and_then(|pp| portrait_stem_under(pp, "beasts/"))
            .map(str::to_owned);
        let boss = extra_boss
            .or(verified_species)
            .or(portrait_beast)
            .or(species)
            .or_else(|| non_empty_trimmed(p.cast_key.as_deref()));
        return (false, boss);
    }

    (false, extra_boss)
}

fn resolve_fighter_preset(p: &PersonRecord) -> Option<String> {
    if let Some(raw) = non_empty_trimmed(p.extras.get("fighter_preset").and_then(Value::as_str)) {
        return Some(
            lookup_d7_player_preset(&raw)
                .map(|(canon, _)| canon.to_owned())
                .unwrap_or(raw),
        );
    }
    if p.is_player {
        let (inferred, _) = auto_match_d7_player_preset(p.origin.as_deref(), p.gender.as_deref());
        return Some(inferred.to_owned());
    }
    None
}

fn lookup_item<'a>(db: &'a WorldDb, item_id: &str) -> Option<&'a ItemRecord> {
    let iid = parse_prefixed_id::<ItemId>("i", item_id)
        .or_else(|| item_id.trim().parse::<ItemId>().ok())?;
    db.items.get(iid)
}

fn combat_item_def<'a>(it: &ItemRecord, data: &'a GameData) -> Option<&'a sim_data::CombatItemDef> {
    non_empty_trimmed(it.named.as_deref())
        .as_deref()
        .and_then(|k| data.combat_items.get_by_key(k))
        .or_else(|| item_template_id(it).and_then(|k| data.combat_items.get_by_key(k)))
}

fn is_weapon_item(it: &ItemRecord, gd: Option<&GameData>) -> bool {
    if let Some(data) = gd {
        if let Some(cit) = combat_item_def(it, data) {
            return cit.role == "weapon";
        }
        if let Some(base) = it.base.as_deref().map(str::trim).filter(|s| !s.is_empty())
            && let Some(bdef) = data.combat_bases.get_by_key(base)
            && bdef.roles.iter().any(|r| r == "weapon")
        {
            return true;
        }
    }
    it.kind
        .as_deref()
        .is_some_and(|k| k.trim().eq_ignore_ascii_case("weapon"))
}

fn weapon_category_from_token(raw: &str) -> Option<&'static str> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "phi_kiem" | "sword" | "kiem" | "blade" | "twin_blades" => Some("sword"),
        "thuong" | "mao" | "sao_do" | "polearm" | "spear" | "halberd" => Some("polearm"),
        "con" | "staff" | "cudgel" => Some("staff"),
        "phu" | "bua_ren" | "axe" | "hammer" => Some("axe"),
        "cam" | "zither" | "guqin" => Some("zither"),
        "flute" | "sao" | "dich" => Some("flute"),
        "phien" | "quat_so" | "fan" => Some("fan"),
        "cung" | "bow" => Some("bow"),
        "an" | "seal" => Some("seal"),
        "cham" | "tien_tieu" | "keo_cat" | "needle" => Some("needle"),
        "ho_lo" | "gourd" => Some("gourd"),
        "but_long" | "brush" => Some("brush"),
        "ban_tinh" | "abacus" => Some("abacus"),
        "chuong_rong" | "bell" => Some("bell"),
        "talisman" | "phu_luc" | "phu_bao" => Some("talisman"),
        "whisk" | "phat_tran" => Some("whisk"),
        _ => None,
    }
}

fn classify_weapon_item(it: &ItemRecord) -> Option<String> {
    for cand in [
        it.base.as_deref(),
        it.named.as_deref(),
        item_template_id(it),
        it.kind.as_deref(),
    ] {
        if let Some(tok) = cand.and_then(weapon_category_from_token) {
            return Some(tok.to_owned());
        }
    }
    if let Some(named) = non_empty_trimmed(it.named.as_deref()) {
        for part in named.split(|c: char| !c.is_alphanumeric()) {
            if let Some(tok) = weapon_category_from_token(part) {
                return Some(tok.to_owned());
            }
        }
    }
    non_empty_trimmed(it.base.as_deref()).map(|b| b.to_ascii_lowercase())
}

fn resolve_weapon_type(p: &PersonRecord, db: &WorldDb, gd: Option<&GameData>) -> Option<String> {
    let slots = equipped_slot_map(p);
    for (slot, item_id) in slots.iter() {
        if (slot == "weapon" || slot.starts_with("weapon:"))
            && let Some(it) = lookup_item(db, item_id)
            && let Some(cat) = classify_weapon_item(it)
        {
            return Some(cat);
        }
    }
    for (_, item_id) in slots.iter() {
        if let Some(it) = lookup_item(db, item_id)
            && is_weapon_item(it, gd)
            && let Some(cat) = classify_weapon_item(it)
        {
            return Some(cat);
        }
    }
    None
}

fn canonical_element_slug(raw: &str) -> Option<&'static str> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "kim" | "metal" => Some("kim"),
        "moc" | "wood" => Some("moc"),
        "thuy" | "water" => Some("thuy"),
        "hoa" | "fire" => Some("hoa"),
        "tho" | "earth" => Some("tho"),
        "bang" | "ice" | "frost" => Some("bang"),
        "loi" | "lightning" | "thunder" => Some("loi"),
        "phong" | "wind" => Some("phong"),
        "am" | "dark" | "shadow" | "yin" => Some("am"),
        "duong" | "light" | "yang" | "quang" => Some("duong"),
        "huyet" | "blood" => Some("huyet"),
        "doc" | "poison" => Some("doc"),
        "kiem" | "sword" | "blade" => Some("kiem"),
        "luc" | "force" => Some("luc"),
        _ => None,
    }
}

fn resolve_root_elements(p: &PersonRecord) -> Vec<String> {
    let root = extract_root_state(p);
    let mut weights: OrdMap<&'static str, f64> = OrdMap::new();
    for (k, &v) in root.variants.iter().chain(root.elements.iter()) {
        if v.is_finite()
            && v > 0.0
            && let Some(slug) = canonical_element_slug(k)
        {
            let cur = weights.get(&slug).copied().unwrap_or(0.0);
            if v > cur {
                weights.insert(slug, v);
            }
        }
    }
    if weights.is_empty() {
        let fallback = primary_element(p);
        let slug = canonical_element_slug(&fallback).unwrap_or("kim");
        return vec![slug.to_owned()];
    }
    let mut pairs: Vec<(&'static str, f64)> = weights.iter().map(|(&k, &v)| (k, v)).collect();
    pairs.sort_by(|a, b| b.1.total_cmp(&a.1).then_with(|| a.0.cmp(b.0)));
    pairs.truncate(3);
    pairs.into_iter().map(|(s, _)| s.to_owned()).collect()
}

fn ward_look_from_token(raw: &str) -> &'static str {
    let low = raw.trim().to_ascii_lowercase();
    let tokens: Vec<&str> = low
        .split(|c: char| !c.is_alphanumeric())
        .filter(|t| !t.is_empty())
        .collect();
    let has_any = |needles: &[&str]| needles.iter().any(|n| tokens.contains(n));
    let has_kim_cuong = tokens.windows(2).any(|w| w == ["kim", "cuong"]);

    if has_any(&["talisman", "phu", "fu", "vajra"]) || has_kim_cuong {
        return "talisman";
    }
    if has_any(&["lotus", "wood", "jade", "moc"]) {
        return "jade_lotus";
    }
    if has_any(&["obsidian", "void", "shadow", "blood", "huyet"]) {
        return "obsidian";
    }
    if has_any(&["frost", "ice", "pear", "glacier", "bang"]) {
        return "frost_aegis";
    }
    if has_any(&[
        "flame",
        "fire",
        "phoenix",
        "cinder",
        "smouldering",
        "furnace",
        "hoa",
    ]) {
        return "flame";
    }
    if has_any(&[
        "earth",
        "stone",
        "mountain",
        "cornerstone",
        "boulder",
        "tortoise",
        "quy",
        "tho",
    ]) {
        return "earth";
    }
    if has_any(&[
        "cloud",
        "cloudflash",
        "mist",
        "hex",
        "parasol",
        "veil",
        "stormveil",
        "sail",
        "storm",
        "scattering",
    ]) {
        return "hex_cloud";
    }
    if has_any(&["sword", "blade", "thorn", "thorns", "edge", "kiem"]) {
        return "sword";
    }
    if has_any(&["porcelain", "water", "tide", "thuy"]) {
        return "porcelain";
    }
    "brass_bell"
}

fn item_primary_ward_id(it: &ItemRecord, gd: Option<&GameData>) -> Option<String> {
    if let Some(arr) = it.wards.as_ref().and_then(Value::as_array) {
        for entry in arr {
            if let Some(s) = entry.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                return Some(s.to_owned());
            }
            if let Some(s) = entry
                .get("id")
                .or_else(|| entry.get("name"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return Some(s.to_owned());
            }
        }
    }
    let has_named = non_empty_trimmed(it.named.as_deref()).is_some();
    if let Some(data) = gd {
        if let Some(cit) = combat_item_def(it, data)
            && let Some(w) = cit.wards.first()
            && !w.id.trim().is_empty()
        {
            return Some(w.id.clone());
        }
        if !has_named
            && let Some(base) = it.base.as_deref().map(str::trim).filter(|s| !s.is_empty())
            && let Some(bdef) = data.combat_bases.get_by_key(base)
            && let Some(cw) = bdef
                .common_ward
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
        {
            return Some(cw.to_owned());
        }
    }
    None
}

fn resolve_ward_style_hint(
    p: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<String> {
    let slots = equipped_slot_map(p);
    // 1. Prioritize dedicated ward / body gear slots first.
    for (slot, item_id) in slots.iter() {
        let is_def_slot =
            slot.starts_with("ward") || slot.starts_with("body") || slot.starts_with("armor");
        if is_def_slot
            && let Some(it) = lookup_item(db, item_id)
            && let Some(wid) = item_primary_ward_id(it, gd)
        {
            return Some(ward_look_from_token(&wid).to_owned());
        }
    }
    // 2. Any other equipped item carrying a ward.
    for (_, item_id) in slots.iter() {
        if let Some(it) = lookup_item(db, item_id)
            && let Some(wid) = item_primary_ward_id(it, gd)
        {
            return Some(ward_look_from_token(&wid).to_owned());
        }
    }
    // 3. Slotted defensive/ward talismans.
    if let Some(arr) = p.slotted_talismans.as_ref().and_then(Value::as_array) {
        for entry in arr {
            let iid = entry
                .as_str()
                .or_else(|| entry.get("item_id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if let Some(id_str) = iid
                && let Some(it) = lookup_item(db, id_str)
                && let Some(tpl) = item_template_id(it)
            {
                let low = tpl.to_ascii_lowercase();
                if low.contains("kim_cuong")
                    || low.contains("thuan")
                    || low.contains("ward")
                    || low.contains("ho_than")
                {
                    return Some("talisman".to_owned());
                }
            }
        }
    }
    None
}
