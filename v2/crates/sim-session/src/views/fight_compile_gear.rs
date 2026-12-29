//! Artifact scaling, insect swarm Formula F5 compilation, and `counts`/`tags`/`life`/`meters`/
//! `art_guards` builders (`<= 780` LOC, `RC505-P0-21`, `RC505-P0-22`, `RC505-P2-14`, `RC505-P2-20`).

use serde_json::{Value, json};
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::beasts::colony_slots_total;
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::rules::than_thuc;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::dao::{capability_param_f64, person_capabilities};
use sim_state::WorldDb;

pub(super) use super::fight_compile_beast::{
    compile_beast_build_file, compile_beast_hooks, compile_insect_hooks, has_active_pen,
    has_pack_resonance, infer_beast_family, load_for_count,
};

/// Shared context for [`append_insect_swarms`] (`RC14-5C-25`).
pub(super) struct SwarmCtx<'a> {
    pub person: &'a PersonRecord,
    pub db: &'a WorldDb,
    pub sheet: &'a StatSheet,
    pub i_cfg: &'a OrdMap<String, DataVal>,
    pub u_table: &'a [f64],
    pub u_owner: f64,
    pub basic_cd: f64,
    pub has_cap16: bool,
    pub has_cap17: bool,
    pub active_beasts: &'a [(i64, String)],
    pub gd: &'a GameData,
}

/// Compiles active spirit insect colonies (`linh_trung`) matching v1 `insect_colony_keeper.gd:1488-1594`:
/// keeps undersized colonies (`n_eff < min_dep`) with `payload_active = false`, applies Beast Pen +
/// Cap #16 slot/budget rules + reverse-priority `evaluate_overload_trim`, and computes dynamic
/// `pack_resonance` from active beasts (`RC14-5C-25`).
pub(super) fn append_insect_swarms(
    ctx: &SwarmCtx<'_>,
    comps: &mut Vec<Value>,
    comp_effects: &mut Vec<Value>,
) {
    let Some(arr) = ctx
        .person
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
    else {
        return;
    };
    let ul_arr = cfg_f_vec(ctx.i_cfg, "unit_load", &[0.25, 0.5, 1.0, 2.0, 4.0]);
    let nref_arr = cfg_f_vec(ctx.i_cfg, "n_ref", &[50.0, 120.0, 300.0, 750.0, 1800.0]);
    let n_deploy_min = cfg_f_vec(ctx.i_cfg, "n_deploy_min", &[5.0, 12.0, 30.0, 75.0, 180.0]);
    let c_base = cfg_f(ctx.i_cfg, "c_swarm_base", 0.45);
    let s_exp = cfg_f(ctx.i_cfg, "s_n_exp", 0.35).max(0.05);
    let cd_scale = cfg_f(ctx.i_cfg, "swarm_cd_scale", 0.25);
    let sov_pow = cfg_f(ctx.i_cfg, "sovereign_power_mult", 1.15);
    let pr_pay = cfg_f(ctx.i_cfg, "pack_resonance_payload_mult", 1.10);
    let cross_load_m = cfg_f(ctx.i_cfg, "cross_realm_load_mult", 3.0);
    let sov_load_m = cfg_f(ctx.i_cfg, "sovereign_load_mult", 0.85);
    let pr_load_m = cfg_f(ctx.i_cfg, "pack_resonance_load_mult", 0.90);
    let ngu_thu_lv = ctx
        .person
        .skills
        .as_ref()
        .and_then(|s| s.get("ngu_thu"))
        .map_or(0, |e| e.level.max(0));
    let swarm_cap = colony_slots_total(
        ctx.gd,
        ngu_thu_lv,
        has_active_pen(ctx.db, ctx.person),
        ctx.has_cap16,
    ) as usize;
    let per_lv_b = cfg_f(ctx.i_cfg, "swarm_budget_per_level", 0.12);
    let min_ctrl_m = cfg_f(ctx.i_cfg, "swarm_control_min_mult", 0.25);
    let cap16_ctrl = if ctx.has_cap16 {
        capability_param_f64(ctx.gd, 16, "swarm_control_pct", 50.0)
    } else {
        0.0
    };
    let ts = than_thuc(ctx.person, ctx.gd, ctx.sheet).total.max(1.0);
    let ctrl_m =
        (1.0 + (ctx.sheet.total("swarm_control_pct") + cap16_ctrl) / 100.0).max(min_ctrl_m);
    let b_swarm = gmath::floori(ts * (1.0 + (ngu_thu_lv as f64) * per_lv_b) * ctrl_m).max(1);
    let cap17_mult = if ctx.has_cap17 {
        capability_param_f64(ctx.gd, 17, "share_mult", 2.0)
    } else {
        1.0
    };
    struct SwarmEntry<'a> {
        id: String,
        sid: String,
        name: String,
        dtype: String,
        sp_cd_mult: f64,
        sp_def: Option<&'a DataVal>,
        tier: usize,
        min_dep: u64,
        n_eff: u64,
        eff_ul: f64,
        load: i64,
        sovereign: bool,
        pack_resonance: bool,
        explicit_payload_ok: bool,
    }
    let mut deployed: Vec<SwarmEntry<'_>> = Vec::new();
    for (idx, c) in arr.iter().enumerate() {
        let mode = c.get("mode").and_then(Value::as_str);
        let dormant =
            mode == Some("dormant") || c.get("dormant").and_then(Value::as_bool) == Some(true);
        let deploy_cnt = c.get("deploy_count").and_then(Value::as_u64);
        let is_dep = deploy_cnt.map_or_else(
            || {
                c.get("deployed")
                    .or_else(|| c.get("active"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            },
            |d| d > 0,
        );
        if !is_dep || dormant {
            continue;
        }
        let pop = c
            .get("population")
            .or_else(|| c.get("count"))
            .and_then(Value::as_u64)
            .unwrap_or(0);
        let n_dep = deploy_cnt.map_or(pop, |d| d.min(pop));
        if n_dep == 0 {
            continue;
        }
        if deployed.len() >= swarm_cap {
            break;
        }
        let cid = c
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("col_{idx}"));
        let sid = c
            .get("species_id")
            .or_else(|| c.get("species"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or("swarm")
            .to_owned();
        let sp_def = ctx
            .i_cfg
            .get("species")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(&sid));
        let sp_el = sp_def
            .and_then(|d| d.get("element"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        let dtype = sp_def
            .and_then(|d| d.get("dtype"))
            .and_then(DataVal::as_str)
            .or_else(|| c.get("dtype").and_then(Value::as_str))
            .unwrap_or("phys")
            .to_owned();
        let name = sp_def
            .and_then(|d| d.get("name_vi").or_else(|| d.get("name")))
            .and_then(DataVal::as_str)
            .or_else(|| c.get("name").and_then(Value::as_str))
            .unwrap_or(&sid)
            .to_owned();
        let sp_cd_mult = sp_def
            .and_then(|d| d.get("species_cd_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0);
        let max_t = ctx
            .u_table
            .len()
            .saturating_sub(1)
            .min(nref_arr.len().saturating_sub(1)) as i64;
        let t = c
            .get("tier")
            .or_else(|| c.get("realm_index"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .clamp(0, max_t) as usize;
        let min_dep = n_deploy_min.get(t).copied().unwrap_or(1.0).max(1.0) as u64;
        let sovereign = c.get("sovereign").and_then(Value::as_bool).unwrap_or(false);
        let pack_resonance = has_pack_resonance(ctx.gd, t as i64, sp_el, ctx.active_beasts);
        let mut eff_ul = ul_arr[t.min(ul_arr.len().saturating_sub(1))];
        if (t as i64) > ctx.person.realm_index {
            eff_ul *= cross_load_m;
        }
        if sovereign {
            eff_ul *= sov_load_m;
        }
        if pack_resonance {
            eff_ul *= pr_load_m;
        }
        let load = load_for_count(n_dep, eff_ul);
        deployed.push(SwarmEntry {
            id: cid,
            sid,
            name,
            dtype,
            sp_cd_mult,
            sp_def,
            tier: t,
            min_dep,
            n_eff: n_dep,
            eff_ul,
            load,
            sovereign,
            pack_resonance,
            explicit_payload_ok: c
                .get("payload_active")
                .and_then(Value::as_bool)
                .unwrap_or(true),
        });
    }
    // Reverse-priority Overload Trim (`insect_colony_keeper.gd:299-350`).
    let mut total_load: i64 = deployed.iter().map(|e| e.load).sum();
    if total_load > b_swarm {
        for k in (0..deployed.len()).rev() {
            let excess = total_load - b_swarm;
            if excess <= 0 {
                break;
            }
            let ld_k = deployed[k].load;
            if ld_k <= 0 {
                continue;
            }
            let (new_n, mut new_l) = if ld_k <= excess {
                (0_u64, 0_i64)
            } else {
                let target_load = ld_k - excess;
                let eul_k = deployed[k].eff_ul.max(1e-9);
                let mut n = gmath::floori((target_load as f64) / eul_k + 1e-9).max(0) as u64;
                let mut l = load_for_count(n, eul_k);
                while n > 0 && l > target_load {
                    n -= 1;
                    l = load_for_count(n, eul_k);
                }
                if k > 0 && n > 0 && n < deployed[k].min_dep {
                    n = 0;
                    l = 0;
                }
                (n, l)
            };
            if new_n == 0 {
                new_l = 0;
            }
            total_load = total_load - ld_k + new_l;
            deployed[k].n_eff = new_n;
            deployed[k].load = new_l;
        }
    }
    deployed.retain(|e| e.n_eff > 0);
    let mut z_all = 0.0_f64;
    let mut z_pay = 0.0_f64;
    let mut metrics: Vec<(f64, f64, f64, bool)> = Vec::with_capacity(deployed.len());
    for e in &deployed {
        let u_ratio = ctx.u_table[e.tier] / ctx.u_owner;
        let n_ratio = (e.n_eff as f64) / nref_arr[e.tier].max(1.0);
        let s_n = gmath::pow(n_ratio, s_exp);
        let z_i = gmath::pow(u_ratio, 1.0 / s_exp) * n_ratio;
        let payload_active = e.n_eff >= e.min_dep && e.explicit_payload_ok;
        z_all += z_i;
        if payload_active {
            z_pay += z_i;
        }
        metrics.push((u_ratio, s_n, z_i, payload_active));
    }
    for (p, (u_ratio, s_n, z_i, payload_active)) in deployed.into_iter().zip(metrics) {
        let c_split = if z_all > 0.0 {
            gmath::pow(z_i / z_all, 1.0 - s_exp)
        } else {
            0.0
        };
        let p_split = if payload_active && z_pay > 0.0 {
            gmath::pow(z_i / z_pay, 1.0 - s_exp)
        } else {
            0.0
        };
        let sov_m = if p.sovereign { sov_pow } else { 1.0 };
        let pr_m = if p.pack_resonance { pr_pay } else { 1.0 };
        let c_swarm = (c_base * cap17_mult * u_ratio * s_n * c_split * sov_m).max(0.0);
        let cd = (p.sp_cd_mult * ctx.basic_cd) / (1.0 + cd_scale * gmath::ln(1.0 + s_n)).max(0.01);
        let comp_id = format!("colony:{}", p.id);
        comps.push(json!({
            "c": c_swarm,
            "dtype": p.dtype,
            "cd": cd,
            "tags": ["companion", "insect", "swarm", p.sid, comp_id.clone()],
            "comp_id": comp_id,
            "comp_name": p.name,
            "comp_kind": "swarm",
            "count": p.n_eff,
            "share_dr_applied": true,
        }));
        if payload_active && let Some(sp_def) = p.sp_def {
            let p_scale = s_n * p_split * u_ratio * sov_m * pr_m;
            if p_scale > 0.0 {
                comp_effects.extend(compile_insect_hooks(ctx.i_cfg, sp_def, &comp_id, p_scale));
            }
        }
    }
}

/// Computes scaled artifact attack/defense totals matching v1 `combat_power.gd:447-550`.
#[must_use]
pub(super) fn scaled_artifact_numbers(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    it: &ItemRecord,
    slot_name: Option<&str>,
    base_counts: &OrdMap<String, usize>,
    now_season: i64,
) -> (f64, f64) {
    let raw_atk = it.attack.unwrap_or(0.0).max(0.0);
    let raw_def = it.defense.unwrap_or(0.0).max(0.0);
    if raw_atk == 0.0 && raw_def == 0.0 {
        return (0.0, 0.0);
    }
    let single = sheet.has_flag("single_artifact");
    let el_match_pct = if gd.items_artifacts.element_match_bonus_pct > 0.0 {
        gd.items_artifacts.element_match_bonus_pct
    } else {
        15.0
    };
    let single_mult = gd
        .items_artifacts
        .equip
        .get("single_artifact_keystone_mult")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.5);
    let base_mult = 1.0 + sheet.total("artifact_power_pct") / 100.0;
    let mut el_aff = 0.0_f64;
    let mut art_atk_pct = 0.0_f64;
    let mut art_def_pct = 0.0_f64;
    let scan_entries =
        |val_opt: Option<&Value>, key_field: &str, atk: &mut f64, def: &mut f64, aff: &mut f64| {
            if let Some(arr) = val_opt.and_then(Value::as_array) {
                for a in arr {
                    let unscoped = a
                        .get("scope")
                        .and_then(Value::as_array)
                        .is_none_or(Vec::is_empty);
                    if !unscoped {
                        continue;
                    }
                    let val = a.get("value").and_then(Value::as_f64).unwrap_or(0.0);
                    match a.get(key_field).and_then(Value::as_str).unwrap_or("") {
                        "artifact_attack_pct" => *atk += val,
                        "artifact_defense_pct" => *def += val,
                        "element_affinity_pct" => *aff += val,
                        _ => {}
                    }
                }
            }
        };
    scan_entries(
        it.affixes.as_ref(),
        "stat",
        &mut art_atk_pct,
        &mut art_def_pct,
        &mut el_aff,
    );
    scan_entries(
        it.modifiers.as_ref(),
        "key",
        &mut art_atk_pct,
        &mut art_def_pct,
        &mut el_aff,
    );
    let mut mult = base_mult;
    if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
        let lc = LinhCan::from_person(person);
        if lc.has(el) {
            mult += (el_match_pct + el_aff) / 100.0;
        }
    }
    if single && slot_name == Some("extra") {
        mult *= single_mult;
    }
    let caps = person_capabilities(person);
    if let Some(bk) = it.base.as_deref().filter(|s| !s.is_empty())
        && caps.contains(&1)
        && base_counts.get(bk).copied().unwrap_or(0) >= 2
    {
        let cap1_pct = capability_param_f64(gd, 1, "attack_pct", 15.0);
        mult += cap1_pct / 100.0;
    }
    let natal_mult = if !person.natal_paused.unwrap_or(false)
        && person.natal_item_id.as_deref() == Some(it.id.as_str())
    {
        let ticked = person.natal_seasons.unwrap_or(0.0).max(0.0);
        let base_s = person.natal_base_seasons.unwrap_or(0).max(0) as f64;
        let eff_s = if person.is_player {
            ticked
        } else if let Some(anchor) = person.natal_anchor_season.filter(|&a| a >= 0) {
            let rate = if caps.contains(&3) { 2.0 } else { 1.0 };
            base_s + ((now_season - anchor).max(0) as f64) * rate
        } else if ticked > 0.0 && base_s == 0.0 {
            ticked
        } else {
            0.0
        };
        let natal_k = gd
            .crafting_refining
            .config
            .get("natal_k")
            .and_then(DataVal::as_f64)
            .unwrap_or(5.0);
        let spy = gd
            .cultivation_realms_meta
            .sections
            .get("cultivation")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get("seasons_per_year"))
            .and_then(DataVal::as_f64)
            .unwrap_or(4.0)
            .max(1.0);
        if eff_s > 0.0 && natal_k > 0.0 {
            1.0 + (natal_k * gmath::sqrt(eff_s / spy)) / 100.0
        } else {
            1.0
        }
    } else {
        1.0
    };
    let atk = raw_atk * mult * natal_mult * (1.0 + art_atk_pct / 100.0).max(0.0);
    let def = raw_def * mult * natal_mult * (1.0 + art_def_pct / 100.0).max(0.0);
    (atk.max(0.0), def.max(0.0))
}

pub(super) fn cfg_f(cfg: &OrdMap<String, DataVal>, key: &str, default: f64) -> f64 {
    cfg.get(key).and_then(DataVal::as_f64).unwrap_or(default)
}

pub(super) fn cfg_f_vec(cfg: &OrdMap<String, DataVal>, key: &str, default: &[f64]) -> Vec<f64> {
    cfg.get(key)
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| default.to_vec())
}

/// Builds `counts`, `tags`, `life`, and `meters` JSON objects matching `fighter_compiler_fast.gd:578-687`.
#[must_use]
pub(crate) fn build_counts_tags_life_meters(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    owned_items: &[ItemRecord],
    used_ids: &[String],
    ctx: super::fight_compile_life::LifeEffectsCtx<'_>,
) -> (Value, Vec<String>, Value, Value) {
    let tech_effects = ctx.tech_effects;
    let lc = LinhCan::from_person(person);
    let mut swords = 0_i64;
    let mut weapons = 0_i64;
    for iid in used_ids {
        let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        let bk = it.base.as_deref().unwrap_or("");
        // Use authoritative `gd.dao_do_tree.sword_bases` instead of substring matching (`RC505-P2-14`).
        if !bk.is_empty() && gd.dao_do_tree.sword_bases.iter().any(|sb| sb == bk) {
            swords += 1;
        }
        if let Some(bd) = gd.combat_bases.get_by_key(bk)
            && bd.roles.iter().any(|r| r == "weapon")
        {
            weapons += 1;
        }
    }
    let extra_limit = sheet.cached_control().map_or(0_i64, |c| c.limit);
    let extra_used = sheet
        .cached_control()
        .map_or(0_i64, |c| c.extra.len() as i64);
    let counts = json!({
        "empty_extra_slots": (extra_limit - extra_used).max(0),
        "carried_sword": swords,
        "sword_count": swords,
        "weapon_count": weapons,
        "root_elements": lc.base_count() as i64,
    });

    let mut tags: Vec<String> = Vec::new();
    let mut check_tag = |raw: &str| {
        let low = raw.to_ascii_lowercase();
        if low.contains("demon") && !tags.iter().any(|t| t == "demonic") {
            tags.push("demonic".to_owned());
        }
        if low.contains("ghost") && !tags.iter().any(|t| t == "ghost") {
            tags.push("ghost".to_owned());
        }
        if (low.contains("undead") || low.contains("corpse")) && !tags.iter().any(|t| t == "undead")
        {
            tags.push("undead".to_owned());
        }
    };
    if let Some(nt) = person.npc_traits.as_ref() {
        for s in nt
            .personality
            .iter()
            .chain(nt.fate.iter())
            .chain(nt.path.iter())
            .chain(nt.health.iter())
        {
            check_tag(s);
        }
        for s in [
            nt.calling.as_deref(),
            nt.upbringing.as_deref(),
            nt.lifestyle.as_deref(),
        ]
        .into_iter()
        .flatten()
        {
            check_tag(s);
        }
        for g in &nt.gained {
            check_tag(&g.id);
        }
        for t in &nt.talent {
            check_tag(&t.id);
        }
    }

    let mut life = serde_json::Map::new();
    life.insert(
        "dao_tam".to_owned(),
        json!(sheet.effective("dao_tam", person)),
    );
    life.insert("dan_doc".to_owned(), json!(person.dan_doc));
    life.insert("age_years".to_owned(), json!(person.age));
    if let Some(skills) = person.skills.as_ref() {
        for sid in [
            "dan_dao",
            "luyen_khi",
            "linh_thuc",
            "phu_luc",
            "tran_phap",
            "ngu_thu",
        ] {
            if let Some(e) = skills.get(sid)
                && e.level > 0
            {
                life.insert(format!("skill.{sid}"), json!(e.level as f64));
            }
        }
    }
    for st_key in [
        "travel_speed_pct",
        "pill_effect_pct",
        "herb_growth_pct",
        "alchemy_success",
        "refining_success",
        "dan_doc_resist_pct",
    ] {
        let sv = sheet.total(st_key);
        if sv.abs() > 1e-9 {
            life.insert(format!("skill.{st_key}"), json!(sv));
        }
    }
    super::fight_compile_life::insert_life_stat_facts(
        person,
        ctx.db,
        sheet,
        ctx.held_effects,
        &mut life,
    );

    let mut meters = serde_json::Map::new();
    let has_ptb = tech_effects.iter().any(|ef| {
        ef.as_str()
            .is_some_and(|s| s.split(" (").next() == Some("Playing Past the Break"))
    });
    if has_ptb {
        let th = sheet.effective("than_hon", person);
        let kv = sheet.effective("khi_van", person);
        let start = person
            .fight_meters
            .as_ref()
            .and_then(|m| m.get("playing_past_the_break"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .clamp(0.0, 1.0);
        meters.insert(
            "playing_past_the_break".to_owned(),
            json!({ "start": start, "p": ((th + kv) / 400.0).clamp(0.0, 1.0) }),
        );
    }

    (counts, tags, Value::Object(life), Value::Object(meters))
}

/// Builds the Cap #16 inline penalty effect (`fighter_compiler.gd:1027-1035`).
#[must_use]
pub(crate) fn cap16_inline_effect(gd: &GameData) -> Value {
    let dmg_pen = capability_param_f64(gd, 16, "closes_non_comp_dmg_more", -0.15);
    let cost_pen = capability_param_f64(gd, 16, "closes_art_cost_pct", 15.0);
    json!({
        "id": "cap:16:closes",
        "on": "always",
        "do": [
            { "mod": { "dmg_more": dmg_pen, "kind": "art" } },
            { "mod": { "dmg_more": dmg_pen, "kind": "basic" } },
            { "mod": { "cost_red": -cost_pen / 100.0 } },
        ],
    })
}

/// Splits `s` on ASCII keyword `kw` case-insensitively and trims each segment.
fn split_guard_kw<'a>(s: &'a str, kw: &str) -> Vec<&'a str> {
    let bytes = s.as_bytes();
    let klen = kw.len();
    let (mut parts, mut start, mut i) = (Vec::new(), 0, 0);
    while i + klen <= bytes.len() {
        if bytes[i..i + klen].eq_ignore_ascii_case(kw.as_bytes()) {
            parts.push(s[start..i].trim());
            i += klen;
            start = i;
        } else {
            i += 1;
        }
    }
    parts.push(s[start..].trim());
    parts
}

/// Parses one v1 predicate clause (`own.hp_share<=0.50`, `foe.hp_share<=0.35`, `fight.time>=10`).
fn parse_guard_clause(clause: &str) -> Option<Value> {
    let trimmed = clause.trim();
    if trimmed.is_empty() || trimmed.len() > 64 {
        return None;
    }
    let (lhs, op, rhs) = ["<=", ">=", "==", "<", ">"]
        .iter()
        .find_map(|&op| trimmed.split_once(op).map(|(l, r)| (l.trim(), op, r.trim())))?;
    let read = match lhs.to_ascii_lowercase().as_str() {
        "own.hp_share" => "own.hp_share",
        "own.qi_share" => "own.qi_share",
        "foe.hp_share" => "foe.hp_share",
        "foe.qi_share" => "foe.qi_share",
        "own.ward_share" => "own.ward_share",
        "foe.ward_share" => "foe.ward_share",
        "own.cleansable" => "own.cleansable",
        "foe.cleansable" => "foe.cleansable",
        "fight.time" | "time" => "time",
        _ => return None,
    };
    let raw = rhs.trim_end_matches(['%', 's', 'S']).trim().parse::<f64>().ok().filter(|v| v.is_finite())?;
    let value = if rhs.ends_with('%') || (read.ends_with("_share") && raw > 1.0) { raw / 100.0 } else { raw };
    Some(json!({"read": read, "op": op, "value": value}))
}

fn parse_guard_expr(mode: &str) -> Option<Vec<Value>> {
    if mode.is_empty() || mode.len() > 192 {
        return None;
    }
    let (mut out, mut total) = (Vec::new(), 0usize);
    for and_part in split_guard_kw(mode, " AND ") {
        let or_parts = split_guard_kw(and_part, " OR ");
        let mut parsed = Vec::with_capacity(or_parts.len());
        for c in or_parts {
            parsed.push(parse_guard_clause(c)?);
            total += 1;
            if total > 4 { return None; }
        }
        out.push(if parsed.len() == 1 { parsed.pop()? } else { json!({"any": parsed}) });
    }
    (!out.is_empty()).then_some(out)
}

/// Parses one guard mode slug or v1 predicate expression (`AND`/`OR`) into canonical `sim-combat`
/// condition objects (`RC505-P2-14`). `"hp_lt_*"` emits strict `"<"` and `"manual"` emits an
/// unsatisfiable guard so manual arts never auto-fire.
#[must_use]
pub(super) fn parse_guard_mode_conds(mode: &str) -> Option<Vec<Value>> {
    let mode = mode.trim();
    match mode {
        "manual" => Some(vec![json!({"read": "time", "op": ">=", "value": 1.0e9})]),
        "hp_lt_50" => Some(vec![json!({"read": "own.hp_share", "op": "<", "value": 0.50})]),
        "hp_le_50" => Some(vec![json!({"read": "own.hp_share", "op": "<=", "value": 0.50})]),
        "hp_le_30" => Some(vec![json!({"read": "own.hp_share", "op": "<=", "value": 0.30})]),
        "hp_lt_25" => Some(vec![json!({"read": "own.hp_share", "op": "<", "value": 0.25})]),
        "hp_le_25" => Some(vec![json!({"read": "own.hp_share", "op": "<=", "value": 0.25})]),
        "qi_ge_25" => Some(vec![json!({"read": "own.qi_share", "op": ">=", "value": 0.25})]),
        "qi_ge_40" => Some(vec![json!({"read": "own.qi_share", "op": ">=", "value": 0.40})]),
        "qi_ge_65" => Some(vec![json!({"read": "own.qi_share", "op": ">=", "value": 0.65})]),
        "foe_hp_le_35" => Some(vec![json!({"read": "foe.hp_share", "op": "<=", "value": 0.35})]),
        "cleanse_any" => Some(vec![json!({"read": "own.cleansable", "op": ">", "value": 0.0})]),
        "after_6s" => Some(vec![json!({"read": "time", "op": ">=", "value": 6.0})]),
        _ => parse_guard_expr(mode),
    }
}

/// Per-art guard mode: user `guard:<art_id>` extra, else imported v1
/// `interaction_flags["art_guards"][<art_id>]` (string mode slug OR `Value::Array` condition
/// list mapped to `"custom"`, `RC15-5C-12`, `RC16-5C-04`, `fighter_compiler.gd:1259-1270`).
#[must_use]
pub(crate) fn art_guard_mode(person: &PersonRecord, art_id: &str) -> Option<String> {
    if let Some(s) = person
        .extras
        .get(&format!("guard:{art_id}"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return Some(s.to_owned());
    }
    let raw = person
        .interaction_flags
        .as_ref()
        .and_then(|f| f.get("art_guards"))
        .and_then(|g| g.get(art_id))?;
    if let Some(s) = raw.as_str().filter(|s| !s.is_empty()) {
        return Some(s.to_owned());
    }
    if raw.as_array().is_some_and(|arr| !arr.is_empty()) {
        return Some("custom".to_owned());
    }
    None
}

/// Collects per-art guard entries into the `art_guards` JSON map when any exist, preserving
/// imported v1 `Value::Array` condition-dict lists verbatim (`RC16-5C-04`).
#[must_use]
pub(crate) fn collect_art_guards_json(person: &PersonRecord) -> Value {
    let mut guards = serde_json::Map::new();
    let mut ids: Vec<String> = person
        .extras
        .keys()
        .filter_map(|k| k.strip_prefix("guard:").map(str::to_owned))
        .collect();
    let if_guards = person
        .interaction_flags
        .as_ref()
        .and_then(|f| f.get("art_guards"))
        .and_then(Value::as_object);
    if let Some(m) = if_guards {
        ids.extend(m.keys().cloned());
    }
    ids.sort();
    ids.dedup();
    for aid in ids {
        if let Some(mode) = person
            .extras
            .get(&format!("guard:{aid}"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            if mode != "auto"
                && let Some(conds) = parse_guard_mode_conds(mode)
            {
                guards.insert(aid, Value::Array(conds));
            }
            continue;
        }
        if let Some(raw) = if_guards.and_then(|m| m.get(&aid)) {
            if let Some(arr) = raw.as_array().filter(|a| !a.is_empty()) {
                guards.insert(aid, Value::Array(arr.clone()));
            } else if let Some(mode) = raw.as_str().filter(|s| !s.is_empty() && *s != "auto")
                && let Some(conds) = parse_guard_mode_conds(mode)
            {
                guards.insert(aid, Value::Array(conds));
            }
        }
    }
    Value::Object(guards)
}

#[cfg(test)]
mod tests {
    use super::parse_guard_mode_conds;
    use super::super::fight_compile_phu_bao::parse_default_guard_text;
    use serde_json::json;

    #[test]
    fn custom_guard_expressions_compile_accurately() {
        assert_eq!(
            parse_guard_mode_conds("foe.hp_share<=0.35"),
            Some(vec![json!({"read": "foe.hp_share", "op": "<=", "value": 0.35})])
        );
        assert_eq!(
            parse_guard_mode_conds("fight.time>=10"),
            Some(vec![json!({"read": "time", "op": ">=", "value": 10.0})])
        );
        assert_eq!(
            parse_guard_mode_conds("own.hp_share<=0.50 AND own.qi_share>=0.40"),
            Some(vec![
                json!({"read": "own.hp_share", "op": "<=", "value": 0.50}),
                json!({"read": "own.qi_share", "op": ">=", "value": 0.40}),
            ])
        );
        assert_eq!(
            parse_guard_mode_conds("own.hp_share<0.25 or foe.hp_share>0.80"),
            Some(vec![json!({"any": [
                {"read": "own.hp_share", "op": "<", "value": 0.25},
                {"read": "foe.hp_share", "op": ">", "value": 0.80},
            ]})])
        );
        assert_eq!(
            parse_default_guard_text("foe.hp_share<=0.35"),
            vec![json!({"read": "foe.hp_share", "op": "<=", "value": 0.35})]
        );
        assert_eq!(
            parse_default_guard_text("fight.time>=10"),
            vec![json!({"read": "time", "op": ">=", "value": 10.0})]
        );
        assert_eq!(
            parse_default_guard_text("own.hp_share<=0.50 AND own.qi_share>=0.40"),
            vec![
                json!({"read": "own.hp_share", "op": "<=", "value": 0.50}),
                json!({"read": "own.qi_share", "op": ">=", "value": 0.40}),
            ]
        );
        assert_eq!(
            parse_default_guard_text("foe_health_pct >= 60"),
            vec![json!({"read": "foe.hp_share", "op": ">=", "value": 0.60})]
        );
        assert_eq!(
            parse_default_guard_text("own_health_pct <= 50"),
            vec![json!({"read": "own.hp_share", "op": "<=", "value": 0.50})]
        );
        assert!(parse_guard_mode_conds("not_a_valid_guard").is_none());
    }
}
