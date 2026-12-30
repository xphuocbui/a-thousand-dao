//! GameData-backed sect member config, promotion, teaching library, manual hydration,
//! shop, and disciple errand operations (`RC6-03-P1-18`, `RC6-03-P2-25`, `RC6-03-P2-26`).
//!
//! Extracted from `sects/members.rs` to stay well under the 780-LOC cap.

use std::sync::{Arc, Mutex};

use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId, SimResult};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, PersonTechRecord,
};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};

#[path = "members_pavilion.rs"]
mod pavilion;
pub use self::pavilion::{
    PavilionManualTerms, PromotionStep, disciple_errand_params, pavilion_manual_terms,
    promotion_step_from_gd, sect_archetype_from_gd, sect_cong_phap_pool, sect_teaching_entries,
    teaching_contrib_cost,
};

use super::{SectActionResult, change_standing, holder_of, rank_order_opt, standing_key};
use crate::demographics::AdmissionConfig;
use crate::economy::data_val_to_json;
use crate::sects::is_sect_active;

/// Looks up a person's standing record for `sect_id` across canonical `{sid}:{pid}` and legacy
/// `{pid}:{sid}`, `{key}:{pid}`, `{pid}:{key}` key formats (`RC-W4R3-10`).
#[must_use]
pub fn lookup_standing(
    db: &WorldDb,
    sect_id: SectId,
    person_id: PersonId,
) -> Option<&sim_data::StandingRecord> {
    if let Some(rec) = db.standing.get(&standing_key(sect_id, person_id)) {
        return Some(rec);
    }
    let rev = format!("{person_id}:{sect_id}");
    if let Some(rec) = db.standing.get(&rev) {
        return Some(rec);
    }
    let key = db.sects.get(sect_id).map(|s| s.key.as_str()).unwrap_or("");
    if !key.is_empty() {
        let by_key = format!("{key}:{person_id}");
        if let Some(rec) = db.standing.get(&by_key) {
            return Some(rec);
        }
        let rev_key = format!("{person_id}:{key}");
        if let Some(rec) = db.standing.get(&rev_key) {
            return Some(rec);
        }
    }
    None
}

/// Data-driven sect membership, recruitment, and enforcement rules (`sects_members.json`).
#[derive(Debug, Clone)]
pub struct MembersConfig {
    pub recruit_line_base: f64,
    pub recruit_line_per_dial: f64,
    pub join_realm_floor: i64,
    pub hostile_threshold: f64,
    pub atonement_cooldown_seasons: i64,
    pub atonement_stone_cost_base: f64,
    pub atonement_stone_realm_mult: [f64; 5],
    pub atonement_standing_reset: f64,
    pub archetype_recruit_dial: OrdMap<String, f64>,
    pub sect_archetypes: OrdMap<String, String>,
    pub admission: AdmissionConfig,
}

impl Default for MembersConfig {
    fn default() -> Self {
        Self {
            recruit_line_base: 20.0,
            recruit_line_per_dial: 10.0,
            join_realm_floor: 0,
            hostile_threshold: -30.0,
            atonement_cooldown_seasons: 8,
            atonement_stone_cost_base: 500.0,
            atonement_stone_realm_mult: [1.0, 2.0, 4.0, 8.0, 16.0],
            atonement_standing_reset: -20.0,
            archetype_recruit_dial: OrdMap::new(),
            sect_archetypes: OrdMap::new(),
            admission: AdmissionConfig::default(),
        }
    }
}

impl MembersConfig {
    /// Parses [`MembersConfig`] directly from loaded [`GameData`].
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self {
            admission: AdmissionConfig::from_game_data(gd),
            sect_archetypes: gd.sects_members.sect_archetypes.clone(),
            ..Self::default()
        };
        for (arch, dials) in gd.sects_members.archetype_dials.iter() {
            if let Some(&rec) = dials.get("recruitment") {
                cfg.archetype_recruit_dial
                    .insert(arch.clone(), f64::from(rec));
            }
        }
        let sm = &gd.sects_members.config;
        if let Some(v) = sm.get("recruit_line_base").and_then(DataVal::as_f64) {
            cfg.recruit_line_base = v;
        }
        if let Some(v) = sm.get("recruit_line_per_dial").and_then(DataVal::as_f64) {
            cfg.recruit_line_per_dial = v;
        }
        if let Some(v) = sm.get("join_realm_floor").and_then(DataVal::as_i64) {
            cfg.join_realm_floor = v.max(0);
        }
        if let Some(v) = sm.get("hostile_threshold").and_then(DataVal::as_f64) {
            cfg.hostile_threshold = v;
        }
        if let Some(enf) = sm.get("enforcement") {
            if let Some(v) = enf
                .get("atonement_cooldown_seasons")
                .and_then(DataVal::as_i64)
            {
                cfg.atonement_cooldown_seasons = v.max(1);
            }
            if let Some(v) = enf
                .get("atonement_stone_cost_base")
                .and_then(DataVal::as_f64)
            {
                cfg.atonement_stone_cost_base = v.max(0.0);
            }
            if let Some(DataVal::List(list)) = enf.get("atonement_stone_realm_mult") {
                for (idx, item) in list.iter().take(5).enumerate() {
                    if let Some(f) = item.as_f64() {
                        cfg.atonement_stone_realm_mult[idx] = f.max(0.0);
                    }
                }
            }
            if let Some(v) = enf
                .get("atonement_standing_reset")
                .and_then(DataVal::as_f64)
            {
                cfg.atonement_standing_reset = v;
            }
        }
        cfg
    }
}

static MEMBERS_CFG_LATEST: Mutex<Option<MembersConfig>> = Mutex::new(None);

/// Seeds cached sect-member admission, recruitment, and enforcement settings from [`GameData`].
pub fn init_members_config_from_gd(gd: &GameData) {
    let cfg = MembersConfig::from_game_data(gd);
    if let Ok(mut guard) = MEMBERS_CFG_LATEST.lock() {
        *guard = Some(cfg);
    }
}

/// Resolves [`MembersConfig`] from `gd` when supplied, else latest cached or default.
#[must_use]
pub fn members_config_for(gd: Option<&GameData>) -> MembersConfig {
    if let Some(g) = gd {
        return MembersConfig::from_game_data(g);
    }
    if let Ok(guard) = MEMBERS_CFG_LATEST.lock()
        && let Some(ref cfg) = *guard
    {
        return cfg.clone();
    }
    MembersConfig::default()
}

pub(super) fn atonement_terms_from_cfg(cfg: &MembersConfig, realm_index: i64) -> (i64, f64, f64) {
    let idx = realm_index.clamp(0, 4) as usize;
    let min_fine = cfg.atonement_stone_cost_base * cfg.atonement_stone_realm_mult[idx];
    (
        cfg.atonement_cooldown_seasons,
        min_fine,
        cfg.atonement_standing_reset,
    )
}

fn parse_bonuses(list: &[DataVal]) -> Vec<ItemBonusEntry> {
    list.iter()
        .filter_map(|v| {
            let stat = v.get("stat").and_then(DataVal::as_str)?.to_owned();
            let value = v.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            Some(ItemBonusEntry { stat, value })
        })
        .collect()
}

fn parse_abilities(list: &[DataVal]) -> Vec<ItemAbilityEntry> {
    list.iter()
        .filter_map(|v| {
            let ability_id = v
                .get("ability_id")
                .or_else(|| v.get("id"))
                .and_then(DataVal::as_str)?
                .to_owned();
            let unlock_layer = v
                .get("unlock_layer")
                .or_else(|| v.get("layer"))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            Some(ItemAbilityEntry {
                ability_id,
                unlock_layer,
            })
        })
        .collect()
}

/// Hydrates a full [`PersonTechDefRecord`] from `gd.items_cong_phap.templates` first,
/// falling back to the sect's teaching/cong_phap entries.
pub(super) fn hydrate_tech_def_from_gd(
    gd: &GameData,
    sect_key: &str,
    tech_id: &str,
) -> Option<Arc<PersonTechDefRecord>> {
    if let Some((_, _, tpl)) = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, k, t)| *k == tech_id || t.id == tech_id)
    {
        let layers_count = match &tpl.layers {
            DataVal::Int(n) => (*n).max(1),
            DataVal::List(l) => (l.len() as i64).max(1),
            DataVal::Float(f) => (*f as i64).max(1),
            _ => 1,
        };
        let names = match &tpl.names {
            DataVal::List(l) => l
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect(),
            DataVal::Map(m) => m
                .values()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect(),
            _ => Vec::new(),
        };
        let passives =
            (!tpl.passives.is_empty()).then(|| tpl.passives.iter().map(data_val_to_json).collect());
        let effects = tpl.effects.iter().map(data_val_to_json).collect();
        let seal_clusters = tpl.seal_clusters.iter().map(data_val_to_json).collect();
        let origin = match &tpl.origin {
            DataVal::Str(s) => s.clone(),
            _ => tpl.source.clone(),
        };
        return Some(Arc::new(PersonTechDefRecord {
            tech_id: tpl.id.clone(),
            name: tpl.name.clone(),
            tier: i64::from(tpl.tier),
            tier_name: String::new(),
            tech_kind: tpl.tech_kind.clone(),
            layers: layers_count,
            names,
            origin,
            adapted_copy: false,
            abilities: parse_abilities(&tpl.abilities),
            bonuses: parse_bonuses(&tpl.bonuses),
            effects,
            passives,
            seal_clusters,
        }));
    }
    sect_teaching_entries(gd, sect_key)
        .iter()
        .chain(sect_cong_phap_pool(gd, sect_key).iter())
        .find(|e| e.get("id").and_then(DataVal::as_str) == Some(tech_id))
        .map(|e| {
            let bonuses = e
                .get("bonuses")
                .and_then(DataVal::as_list)
                .map_or_else(Vec::new, parse_bonuses);
            let abilities = e
                .get("abilities")
                .and_then(DataVal::as_list)
                .map_or_else(Vec::new, parse_abilities);
            let effects = e
                .get("effects")
                .and_then(DataVal::as_list)
                .map_or_else(Vec::new, |l| l.iter().map(data_val_to_json).collect());
            let passives = e
                .get("passives")
                .and_then(DataVal::as_list)
                .filter(|l| !l.is_empty())
                .map(|l| l.iter().map(data_val_to_json).collect());
            Arc::new(PersonTechDefRecord {
                tech_id: tech_id.to_owned(),
                name: e
                    .get("name")
                    .and_then(DataVal::as_str)
                    .unwrap_or(tech_id)
                    .to_owned(),
                tier: e.get("tier").and_then(DataVal::as_i64).unwrap_or(1),
                tech_kind: e
                    .get("kind")
                    .and_then(DataVal::as_str)
                    .unwrap_or("main")
                    .to_owned(),
                layers: e
                    .get("layers")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1)
                    .max(1),
                bonuses,
                abilities,
                effects,
                passives,
                ..PersonTechDefRecord::default()
            })
        })
}

/// Request bundle for [`learn_sect_manual_checked`].
#[derive(Debug, Clone, Copy)]
pub struct LearnManualReq<'a> {
    pub gd: Option<&'a GameData>,
    pub sect_id: SectId,
    pub person_id: PersonId,
    pub tech_id: &'a str,
    pub cost_contrib: f64,
    pub required_rank: Option<&'a str>,
    pub required_standing: Option<f64>,
    pub realm_min: Option<i64>,
}

/// Buys a sect store item enforcing active-sect, liveness, non-hostile/non-expelled, and finite
/// cost guards (`RC6-03-P2-26`), routing stones to `sect_id` and debiting contribution.
pub fn buy_sect_item(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    cost_stones: f64,
    cost_contrib: f64,
) -> SimResult<SectActionResult> {
    if !cost_stones.is_finite()
        || cost_stones < 0.0
        || !cost_contrib.is_finite()
        || cost_contrib < 0.0
    {
        return Ok(SectActionResult::err(
            "invalid_cost",
            "item costs must be finite and non-negative",
        ));
    }
    if db.sects.get(sect_id).is_none_or(|s| !is_sect_active(s)) {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    if !db
        .people
        .get(person_id)
        .is_some_and(|p| p.alive && !p.is_beast)
    {
        return Ok(SectActionResult::err(
            "invalid_member",
            "buyer must be a living cultivator",
        ));
    }
    let mcfg = members_config_for(None);
    let key = standing_key(sect_id, person_id);
    let (st, contrib, expelled) = db.standing.get(&key).map_or((0.0, 0.0, false), |r| {
        (
            r.standing,
            r.contribution,
            r.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    });
    if expelled {
        return Ok(SectActionResult::err(
            "expelled",
            "expelled cultivators cannot trade in sect treasury",
        ));
    }
    if st <= mcfg.hostile_threshold {
        return Ok(SectActionResult::err(
            "hostile",
            "hostile standing blocks sect treasury purchase",
        ));
    }
    if contrib + 1e-9 < cost_contrib {
        return Ok(SectActionResult::err(
            "contribution",
            "insufficient contribution",
        ));
    }
    let payer = holder_of(db, person_id);
    if db.ledger.balance(&payer) + 1e-9 < cost_stones {
        return Ok(SectActionResult::err("funds", "insufficient stones"));
    }
    if cost_stones > 0.0 {
        let charge = cost_stones.min(db.ledger.balance(&payer)).max(0.0);
        db.ledger.transfer(
            &payer,
            &Holder::Sect(sect_id),
            charge,
            &MoneyCause::Moved("sect_shop".to_owned()),
        )?;
    }
    if cost_contrib > 0.0
        && let Some(rec) = db.standing.get_mut(&key)
    {
        rec.contribution = (rec.contribution - cost_contrib).max(0.0);
    }
    Ok(SectActionResult::ok("purchased"))
}

/// Learns a sect manual by spending contribution points, enforcing membership and standing gates.
pub fn learn_sect_manual(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    tech_id: &str,
    cost_contrib: f64,
) -> SectActionResult {
    learn_sect_manual_checked(
        db,
        &LearnManualReq {
            gd: None,
            sect_id,
            person_id,
            tech_id,
            cost_contrib,
            required_rank: None,
            required_standing: None,
            realm_min: None,
        },
    )
}

/// Learns a sect manual enforcing active-sect, strict `rank_order_opt`, standing, realm, and
/// finite cost gates, initializing `layer: Some(1)` and hydrating `def` (`RC6-03-P2-26`).
pub fn learn_sect_manual_checked(db: &mut WorldDb, req: &LearnManualReq<'_>) -> SectActionResult {
    let (sect_id, person_id, tech_id, cost_contrib) =
        (req.sect_id, req.person_id, req.tech_id, req.cost_contrib);
    if !cost_contrib.is_finite() || cost_contrib < 0.0 {
        return SectActionResult::err("invalid_cost", "contribution cost must be finite >= 0");
    }
    let Some(sect_key_opt) = db
        .sects
        .get(sect_id)
        .filter(|s| is_sect_active(s))
        .map(|s| s.key.clone())
    else {
        return SectActionResult::err("sect_inactive", "sect is not active");
    };
    let tech_key = tech_id.to_owned();
    let sid_s = sect_id.to_string();
    let Some(p) = db.people.get(person_id) else {
        return SectActionResult::err("not_found", "unknown person");
    };
    if !p.alive || p.is_beast || p.sect_id.as_deref() != Some(sid_s.as_str()) {
        return SectActionResult::err("not_member", "must be a living member of this sect");
    }
    if let Some(req_r) = req.required_rank {
        let Some(req_ord) = rank_order_opt(req_r) else {
            return SectActionResult::err("invalid_rank", "unknown required rank");
        };
        let cur_ord = rank_order_opt(p.sect_rank.as_deref().unwrap_or("ngoai_mon")).unwrap_or(0);
        if cur_ord < req_ord {
            return SectActionResult::err("rank_too_low", "rank too low for manual");
        }
    }
    if let Some(min_rl) = req.realm_min
        && p.realm_index < min_rl
    {
        return SectActionResult::err("realm", "realm too low for manual");
    }
    if p.techniques.contains_key(&tech_key) {
        return SectActionResult::err("already_known", "technique already learned");
    }
    let mcfg = members_config_for(req.gd);
    let key = standing_key(sect_id, person_id);
    let (st, contrib, expelled) = db.standing.get(&key).map_or((0.0, 0.0, false), |r| {
        (
            r.standing,
            r.contribution,
            r.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    });
    if expelled || st <= mcfg.hostile_threshold {
        return SectActionResult::err("hostile", "hostile or expelled");
    }
    if let Some(req_st) = req.required_standing
        && st < req_st
    {
        return SectActionResult::err("standing", "standing too low for manual");
    }
    if contrib + 1e-9 < cost_contrib {
        return SectActionResult::err("contribution", "insufficient contribution");
    }
    let skey = sect_key_opt.as_str();
    // `RC3B-P1-13` / `IC-W14-M2-04`: when `gd` is present, validate `tech_id` against the sect's
    // taught catalog and reject untaught/unknown IDs before deducting contribution.
    let hydrated = if let Some(g) = req.gd {
        let cp_pool = sect_cong_phap_pool(g, skey);
        let teach_pool = sect_teaching_entries(g, skey);
        let has_catalog = !skey.is_empty() && (!cp_pool.is_empty() || !teach_pool.is_empty());
        let in_catalog = !has_catalog
            || cp_pool.iter().chain(teach_pool.iter()).any(|e| {
                e.get("id").and_then(DataVal::as_str) == Some(tech_id)
                    || e.get("item_id").and_then(DataVal::as_str) == Some(tech_id)
            });
        if !in_catalog {
            return SectActionResult::err(
                "not_in_catalog",
                "technique is not taught in this sect's catalog",
            );
        }
        let Some(def) = hydrate_tech_def_from_gd(g, skey, tech_id) else {
            return SectActionResult::err(
                "not_in_catalog",
                "technique template not found in game data",
            );
        };
        def
    } else {
        Arc::new(PersonTechDefRecord {
            tech_id: tech_id.to_owned(),
            name: tech_id.to_owned(),
            tier: 1,
            tech_kind: "main".to_owned(),
            layers: 1,
            ..PersonTechDefRecord::default()
        })
    };
    if let Some(rec) = db.standing.get_mut(&key) {
        rec.contribution = (rec.contribution - cost_contrib).max(0.0);
    }
    if let Some(p) = db.people.get_mut(person_id) {
        p.techniques.insert(
            tech_key,
            PersonTechRecord {
                id: Some(tech_id.to_owned()),
                level: Some(1),
                layer: Some(1),
                source: Some("sect".to_owned()),
                def: Some(hydrated),
                ..PersonTechRecord::default()
            },
        );
    }
    SectActionResult::ok(tech_id)
}

/// Dispatches a disciple errand enforcing active-sect, liveness, membership, `su_do` bond, and
/// finite non-negative reward guards (`RC6-03-P2-26`).
pub fn dispatch_disciple_errand(
    db: &mut WorldDb,
    sect_id: SectId,
    disciple_id: PersonId,
    reward_stones: f64,
    reward_contrib: f64,
) -> SimResult<SectActionResult> {
    if !reward_stones.is_finite()
        || reward_stones < 0.0
        || !reward_contrib.is_finite()
        || reward_contrib < 0.0
    {
        return Ok(SectActionResult::err(
            "invalid_amount",
            "errand rewards must be finite and non-negative",
        ));
    }
    if db.sects.get(sect_id).is_none_or(|s| !is_sect_active(s)) {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    let sid_s = sect_id.to_string();
    let Some(has_master_field) = db.people.get(disciple_id).and_then(|p| {
        (p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str()))
            .then(|| p.master_id.as_deref().is_some_and(|m| !m.is_empty()))
    }) else {
        return Ok(SectActionResult::err(
            "invalid_disciple",
            "disciple must be a living member of this sect",
        ));
    };
    let is_su_do = has_master_field || crate::ties::master_of(db, disciple_id).is_some();
    if !is_su_do {
        return Ok(SectActionResult::err(
            "not_disciple",
            "person does not have a su_do master bond",
        ));
    }
    if reward_stones > 0.0 {
        let dest = holder_of(db, disciple_id);
        let pay = reward_stones.min(db.ledger.balance(&Holder::Sect(sect_id)));
        if pay > 0.0 {
            db.ledger.transfer(
                &Holder::Sect(sect_id),
                &dest,
                pay,
                &MoneyCause::Moved("errand".to_owned()),
            )?;
        }
    }
    let _ = change_standing(db, sect_id, disciple_id, 1.0, reward_contrib);
    Ok(SectActionResult::ok("dispatched"))
}
