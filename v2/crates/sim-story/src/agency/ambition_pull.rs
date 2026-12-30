//! Formula B `memory_bias`, `tie_pressure`, and per-season `WorldPullSnapshot` helpers
//! (`npc_memories.gd:221-380`, `npc_agency_engine.gd:3776-3805`, `npc_world_pull.gd:600-760`,
//! `RC4B-P2-24`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId, gmath};
use sim_data::PersonRecord;
use sim_state::WorldDb;

/// Bounded Formula B memory bias (`[-0.15, +0.25]`) matching `NpcMemories.memory_bias`.
#[must_use]
pub fn memory_bias(person: &PersonRecord, goal_id: &str) -> f64 {
    if person.memories.is_empty() {
        return 0.0;
    }
    let canon = match goal_id {
        "pursue_vendetta" => "hunt_rival",
        "seek_breakthrough_resource" => "seek_breakthrough",
        "hunt_lost_relic" => "seek_treasure",
        "court_dao_companion" => "seek_master_or_dao_lu",
        "campaign_war_front" => "serve_sect",
        "migrate_for_qi" => "wander_for_fate",
        "attend_grand_gathering" => "trade_or_auction",
        other => other,
    };
    let mut sum = 0.0_f64;
    for entry in &person.memories {
        let Some(raw) = entry.get("kind").and_then(Value::as_str) else {
            continue;
        };
        let k = match raw.trim() {
            "duel_loss" => "duel_defeat",
            "bond_formed" => "dao_lu_bond",
            "spouse_died" => "widowed",
            s => s,
        };
        sum += memory_goal_weight(k, canon);
    }
    gmath::clamp_f64(sum, -0.15, 0.25)
}

fn memory_goal_weight(kind: &str, goal: &str) -> f64 {
    match (kind, goal) {
        ("betrayal", "hunt_rival") => 0.12,
        ("betrayal", "seek_master_or_dao_lu") => -0.08,
        ("betrayal", "serve_sect") => -0.05,
        ("betrayal", "flee_danger") => 0.04,
        ("duel_win", "hunt_rival") => 0.06,
        ("duel_win", "serve_sect" | "explore_secret_realm") => 0.05,
        ("duel_win", "flee_danger") => -0.06,
        ("duel_defeat", "hunt_rival") => 0.07,
        ("duel_defeat", "seek_breakthrough" | "flee_danger") => 0.06,
        ("duel_defeat", "cultivate_diligently") => 0.05,
        ("tribulation_scar", "seek_breakthrough") => 0.10,
        ("tribulation_scar", "cultivate_diligently") => 0.09,
        ("tribulation_scar", "flee_danger") => 0.07,
        ("tribulation_scar", "explore_secret_realm") => -0.06,
        ("relic_claim", "seek_treasure") => 0.09,
        ("relic_claim", "explore_secret_realm") => 0.07,
        ("relic_claim", "trade_or_auction") => 0.05,
        ("sect_fall", "wander_for_fate") => 0.11,
        ("sect_fall", "hunt_rival") => 0.08,
        ("sect_fall", "flee_danger") => 0.06,
        ("sect_fall", "serve_sect") => -0.08,
        ("forged_art", "seek_breakthrough" | "cultivate_diligently") => 0.06,
        ("forged_art", "seek_master_or_dao_lu") => 0.07,
        ("forged_art", "trade_or_auction") => 0.04,
        ("forged_relic", "seek_treasure") => 0.06,
        ("forged_relic", "trade_or_auction") => 0.07,
        ("forged_relic", "seek_master_or_dao_lu") => 0.05,
        ("founded_clan", "seek_master_or_dao_lu") => 0.08,
        ("founded_clan", "serve_sect") => 0.04,
        ("founded_clan", "wander_for_fate") => -0.07,
        ("took_protege", "seek_master_or_dao_lu") => 0.09,
        ("took_protege", "cultivate_diligently") => 0.05,
        ("took_protege", "wander_for_fate") => -0.04,
        ("usurped_elder", "serve_sect") => 0.09,
        ("usurped_elder", "hunt_rival") => 0.05,
        ("usurped_elder", "wander_for_fate") => -0.06,
        ("ruin_pilgrimage", "explore_secret_realm") => 0.09,
        ("ruin_pilgrimage", "seek_treasure") => 0.08,
        ("ruin_pilgrimage", "wander_for_fate") => 0.06,
        ("dao_lu_bond", "seek_master_or_dao_lu") => 0.09,
        ("dao_lu_bond", "cultivate_diligently") => 0.04,
        ("dao_lu_bond", "hunt_rival") => -0.04,
        ("arc_climax", "explore_secret_realm") => 0.06,
        ("arc_climax", "seek_breakthrough") => 0.05,
        ("arc_climax", "hunt_rival") => 0.04,
        ("realm_breakthrough", "seek_breakthrough") => 0.06,
        ("realm_breakthrough", "cultivate_diligently" | "explore_secret_realm") => 0.05,
        ("seclusion_insight", "seek_breakthrough") => 0.06,
        ("seclusion_insight", "cultivate_diligently") => 0.07,
        ("seclusion_insight", "explore_secret_realm") => 0.03,
        ("alchemy_mastery", "seek_breakthrough") => 0.05,
        ("alchemy_mastery", "cultivate_diligently" | "trade_or_auction") => 0.06,
        ("holy_pilgrimage", "explore_secret_realm") => 0.06,
        ("holy_pilgrimage", "wander_for_fate") => 0.07,
        ("holy_pilgrimage", "cultivate_diligently") => 0.05,
        ("kin_fellowship", "seek_master_or_dao_lu") => 0.06,
        ("kin_fellowship", "serve_sect") => 0.05,
        ("kin_fellowship", "cultivate_diligently") => 0.04,
        ("sought_protege", "seek_master_or_dao_lu") => 0.06,
        ("sought_protege", "wander_for_fate") => 0.05,
        ("sought_protege", "cultivate_diligently") => 0.03,
        ("prestige_gain", "serve_sect") => 0.07,
        ("prestige_gain", "seek_breakthrough") => 0.04,
        ("prestige_gain", "hunt_rival") => 0.03,
        ("widowed", "cultivate_diligently") => 0.06,
        ("widowed", "wander_for_fate") => 0.04,
        ("widowed", "seek_master_or_dao_lu") => -0.06,
        ("divorced", "cultivate_diligently" | "wander_for_fate") => 0.05,
        ("divorced", "seek_master_or_dao_lu") => -0.08,
        _ => 0.0,
    }
}

/// Tie-mask bit flags matching `npc_agency_engine.gd:3760-3805`.
pub const TIE_MASK_FEUD: u8 = 1;
pub const TIE_MASK_RIVAL_OR_ENMITY: u8 = 2;
pub const TIE_MASK_DAO_LU: u8 = 4;
pub const TIE_MASK_BOND: u8 = 8;

/// Computes tie-pressure masks in one linear pass over `db.ties`.
#[must_use]
pub fn collect_tie_masks(db: &WorldDb) -> OrdMap<PersonId, u8> {
    let mut masks: OrdMap<PersonId, u8> = OrdMap::new();
    for (_, tie) in db.ties.iter() {
        let mut bits = 0_u8;
        if tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
        {
            bits |= TIE_MASK_FEUD;
        }
        if let Some(soft) = tie.soft.as_ref()
            && let Some(sk) = soft.get("kind").and_then(Value::as_str)
            && matches!(sk, "rival" | "enmity")
            && soft
                .get("s")
                .or_else(|| soft.get("strength"))
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                > 0.0
        {
            bits |= TIE_MASK_RIVAL_OR_ENMITY;
        }
        if let Some(pin) = tie.pin.as_ref().and_then(Value::as_object) {
            let active = |k: &str| {
                pin.get(k)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            };
            if active("dao_lu") {
                bits |= TIE_MASK_DAO_LU;
            }
            if active("ket_nghia") || active("su_do") {
                bits |= TIE_MASK_BOND;
            }
        }
        if bits == 0 {
            continue;
        }
        for raw in [&tie.a, &tie.b] {
            if let Ok(pid) = raw.parse::<PersonId>() {
                let prev = masks.get(&pid).copied().unwrap_or(0);
                masks.insert(pid, prev | bits);
            }
        }
    }
    masks
}

/// Formula B `tie_pressure` (`[0.0, 3.0]`) matching `npc_agency_engine.gd:3776-3805`.
#[must_use]
pub fn tie_pressure(goal_id: &str, tie_mask: u8, realm_idx: i64, injured: bool) -> f64 {
    let has_feud = (tie_mask & TIE_MASK_FEUD) != 0;
    let has_rival = (tie_mask & TIE_MASK_RIVAL_OR_ENMITY) != 0;
    let has_dao_lu = (tie_mask & TIE_MASK_DAO_LU) != 0;
    let has_bond = (tie_mask & TIE_MASK_BOND) != 0;
    let raw = match goal_id {
        "hunt_rival" | "pursue_vendetta" => {
            let mut tp = 0.0;
            if has_feud {
                tp += 1.6;
            }
            if has_rival {
                tp += 0.7;
            }
            tp
        }
        "seek_master_or_dao_lu" | "court_dao_companion" => {
            let mut tp = 0.0;
            if has_dao_lu {
                tp += 0.8;
            }
            if has_bond {
                tp += 0.4;
            }
            tp
        }
        "flee_danger" if has_feud && (injured || realm_idx <= 1) => 0.8,
        "flee_danger" => 0.0,
        _ => 0.0,
    };
    gmath::clamp_f64(raw, 0.0, 3.0)
}

/// Compact per-season world-pull snapshot built once per tick (`npc_world_pull.gd`).
#[derive(Debug, Default, Clone)]
pub struct WorldPullSnapshot {
    pub has_markets: bool,
    pub has_auctions: bool,
    pub has_secret_realms: bool,
    pub has_relics: bool,
    pub has_tournaments: bool,
    pub has_sects: bool,
    pub median_qi: f64,
    pub top_qi_85: f64,
    pub place_region: OrdMap<String, String>,
    pub place_danger: OrdMap<String, i64>,
    pub place_qi: OrdMap<String, f64>,
    pub crisis_regions: OrdMap<String, ()>,
    pub war_sects: OrdMap<String, ()>,
    pub war_regions: OrdMap<String, ()>,
    pub sect_hq: OrdMap<String, String>,
    /// Hotspot places (open secret realms, active auctions, relic lures, active ruins; `T-073`).
    pub hotspot_places: OrdMap<String, ()>,
    /// Hotspot regions containing secret realms, auctions, relics, wars, crises, or ruins (`T-073`).
    pub hotspot_regions: OrdMap<String, ()>,
}

/// Returns `true` when `person` is a God Mode sculpted chosen one / anointed prodigy (`T-073`).
///
/// Strictly ignores read-only `observer_watched` and UI outliner pins (ADR-0017 invariant).
#[must_use]
pub fn is_sculpted_chosen_one(person: &PersonRecord) -> bool {
    if person.extras.is_empty() {
        return false;
    }
    person
        .extras
        .get("sculpted_chosen_one")
        .and_then(Value::as_bool)
        == Some(true)
        || person.extras.get("divine_touched").and_then(Value::as_bool) == Some(true)
        || person
            .extras
            .get("evergreen_prodigy")
            .and_then(Value::as_bool)
            == Some(true)
        || person
            .extras
            .get("blessed_bloodline")
            .is_some_and(|v| !v.is_null() && v != &Value::Bool(false))
}

impl WorldPullSnapshot {
    /// Builds a read-only world-pull snapshot in one O(places + sects + auctions) pass.
    #[must_use]
    pub fn from_db(db: &WorldDb) -> Self {
        let mut snap = Self::default();
        let mut qi_vals: Vec<f64> = Vec::with_capacity(db.places.len());
        for (_, pl) in db.places.iter() {
            let reg = pl.region_id.clone().unwrap_or_default();
            if !reg.is_empty() {
                snap.place_region.insert(pl.id.clone(), reg);
            }
            let d = pl.danger.unwrap_or(1.0).round() as i64;
            snap.place_danger.insert(pl.id.clone(), d);
            let q = pl
                .qi
                .as_ref()
                .and_then(|v| v.get("density"))
                .and_then(Value::as_f64)
                .or(pl.density)
                .unwrap_or(1.0);
            snap.place_qi.insert(pl.id.clone(), q);
            if !pl.hidden.unwrap_or(false) {
                qi_vals.push(q);
                if pl.market.unwrap_or(false) {
                    snap.has_markets = true;
                }
                if pl.kind.as_deref() == Some("secret_realm")
                    && pl.open.as_ref().and_then(Value::as_bool).unwrap_or(true)
                {
                    snap.has_secret_realms = true;
                    snap.hotspot_places.insert(pl.id.clone(), ());
                    if let Some(reg) = pl.region_id.as_deref().filter(|s| !s.is_empty()) {
                        snap.hotspot_regions.insert(reg.to_owned(), ());
                    }
                }
            }
        }
        if !qi_vals.is_empty() {
            qi_vals.sort_by(f64::total_cmp);
            snap.median_qi = qi_vals[qi_vals.len() / 2];
            snap.top_qi_85 = qi_vals[(qi_vals.len() - 1) * 85 / 100];
        } else {
            snap.median_qi = 1.0;
            snap.top_qi_85 = 0.85;
        }
        if !db.markets.is_empty() {
            snap.has_markets = true;
        }
        for (_, a) in db.auctions.iter() {
            if matches!(
                a.status.as_str(),
                "announced" | "open" | "active" | "bidding"
            ) {
                snap.has_auctions = true;
                if !a.place_id.is_empty() {
                    let pl_s = a.place_id.as_str();
                    snap.hotspot_places.insert(pl_s.to_owned(), ());
                    if let Some(reg) = snap.place_region.get(pl_s) {
                        snap.hotspot_regions.insert(reg.clone(), ());
                    }
                }
            }
        }
        snap.has_tournaments = db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("open_tournament"))
            .and_then(Value::as_bool)
            == Some(true);
        if let Some(ruins) = db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("ruins"))
            .and_then(Value::as_array)
        {
            for r in ruins {
                if r.get("salvage_eligible").and_then(Value::as_bool) != Some(false)
                    && let Some(pl_s) = r.get("place_id").and_then(Value::as_str)
                    && !pl_s.is_empty()
                {
                    snap.hotspot_places.insert(pl_s.to_owned(), ());
                    if let Some(reg) = snap.place_region.get(pl_s) {
                        snap.hotspot_regions.insert(reg.clone(), ());
                    }
                }
            }
        }
        for (_, it) in db.items.iter() {
            let is_lure = it
                .extras
                .get("relic_lure")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let is_unowned_named = it.owner_id.as_deref().is_none_or(str::is_empty)
                && it.named.as_deref().is_some_and(|s| !s.is_empty())
                && !it.lost.unwrap_or(false);
            if is_lure || is_unowned_named {
                snap.has_relics = true;
                if let Some(pl_s) = it.extras.get("place_id").and_then(Value::as_str)
                    && !pl_s.is_empty()
                {
                    snap.hotspot_places.insert(pl_s.to_owned(), ());
                    if let Some(reg) = snap.place_region.get(pl_s) {
                        snap.hotspot_regions.insert(reg.clone(), ());
                    }
                }
            }
        }
        for (_, r) in db.regions.iter() {
            if r.extras.contains_key("crisis_pressure") && !r.id.is_empty() {
                snap.crisis_regions.insert(r.id.clone(), ());
                snap.hotspot_regions.insert(r.id.clone(), ());
            }
        }
        if let Some(arr) = db
            .world
            .extras
            .get("w_evergreen_cycles")
            .and_then(|m| m.get("active_cycles"))
            .and_then(Value::as_array)
        {
            for c in arr {
                if matches!(
                    c.get("kind").and_then(Value::as_str),
                    Some("beast_tide" | "demonic_incursion")
                ) && let Some(rid) = c.get("region_id").and_then(Value::as_str)
                    && !rid.is_empty()
                {
                    snap.crisis_regions.insert(rid.to_owned(), ());
                    snap.hotspot_regions.insert(rid.to_owned(), ());
                }
            }
        }
        for (_, s) in db.sects.iter() {
            if s.status.as_deref().unwrap_or("active") != "active" {
                continue;
            }
            snap.has_sects = true;
            if let Some(hq) = s.hq_place_id.as_deref().filter(|h| !h.is_empty()) {
                snap.sect_hq.insert(s.id.clone(), hq.to_owned());
            }
            if let Some(rel) = s.relation.as_ref().and_then(Value::as_object)
                && rel.values().any(|v| v.as_str() == Some("war"))
            {
                snap.war_sects.insert(s.id.clone(), ());
                if let Some(hq) = s.hq_place_id.as_deref()
                    && let Some(reg) = snap.place_region.get(hq)
                {
                    snap.war_regions.insert(reg.clone(), ());
                    snap.hotspot_regions.insert(reg.clone(), ());
                }
            }
        }
        snap
    }

    /// Returns `true` when `person` stands in or adjacent to an active world hotspot (`T-073`).
    #[must_use]
    pub fn is_near_hotspot(&self, person: &PersonRecord) -> bool {
        let cur_place = person.location_id.as_deref().unwrap_or("");
        if !cur_place.is_empty() && self.hotspot_places.contains_key(cur_place) {
            return true;
        }
        if let Some(reg) = self.place_region.get(cur_place)
            && (self.hotspot_regions.contains_key(reg)
                || self.war_regions.contains_key(reg)
                || self.crisis_regions.contains_key(reg))
        {
            return true;
        }
        let sect_id = person.sect_id.as_deref().unwrap_or("");
        !sect_id.is_empty() && self.war_sects.contains_key(sect_id)
    }

    /// Returns `true` when `person` is an elder/senior figure of an actively warring sect (`T-073`).
    #[must_use]
    pub fn is_warring_elder(&self, person: &PersonRecord) -> bool {
        let sect_id = person.sect_id.as_deref().unwrap_or("");
        if sect_id.is_empty() || !self.war_sects.contains_key(sect_id) {
            return false;
        }
        if person.realm_index >= 2 {
            return true;
        }
        person
            .sect_rank
            .as_deref()
            .is_some_and(crate::agency::tier_cadence::is_senior_rank)
    }

    /// Returns `true` when `person` receives priority S8.3 agency hooks (chosen one or warring elder).
    #[must_use]
    pub fn is_priority_drama_actor(&self, person: &PersonRecord) -> bool {
        is_sculpted_chosen_one(person) || self.is_warring_elder(person)
    }

    /// Evaluates O(1) Formula B `world_pull(p, g)` clamped to `[0.0, 2.5]` (`npc_world_pull.gd`).
    #[must_use]
    pub fn score_pull(&self, person: &PersonRecord, goal_id: &str, purse_stones: f64) -> f64 {
        let cur_place = person.location_id.as_deref().unwrap_or("");
        let cur_reg = self.place_region.get(cur_place).map_or("", String::as_str);
        let sect_id = person.sect_id.as_deref().unwrap_or("");
        let cat = sim_world::demographics::read_breakthrough_catalyst(person);
        let dao_inj = sim_world::demographics::read_dao_injury(person);
        let injured = person.injured_seasons.unwrap_or(0) > 0
            || person.injured_this_season.unwrap_or(false)
            || dao_inj.severity > 0.0;
        let chosen = is_sculpted_chosen_one(person);
        let war_elder = self.is_warring_elder(person);
        let near_hotspot = self.is_near_hotspot(person);
        let mut raw = match goal_id {
            "explore_secret_realm" => {
                if self.has_secret_realms {
                    0.75 + if person.realm_index >= 1 { 0.15 } else { 0.0 }
                } else {
                    0.0
                }
            }
            "seek_treasure" => {
                if self.has_relics {
                    0.85 + if person.realm_index >= 1 { 0.15 } else { 0.0 }
                } else if self.has_secret_realms {
                    0.35
                } else {
                    0.0
                }
            }
            "seek_breakthrough" => {
                if cat.bonus > 0.0 {
                    0.80
                } else {
                    0.0
                }
            }
            "serve_sect" => {
                if sect_id.is_empty() {
                    return 0.0;
                }
                let mut v = 0.20;
                if self.war_sects.contains_key(sect_id) {
                    v += 1.25;
                }
                if self.has_tournaments {
                    v += 0.45;
                }
                if !cur_reg.is_empty() && self.crisis_regions.contains_key(cur_reg) {
                    v += 0.40;
                }
                if let Some(hq) = self.sect_hq.get(sect_id)
                    && !cur_place.is_empty()
                    && cur_place != hq
                {
                    v += 2.20;
                }
                v
            }
            "trade_or_auction" => {
                let mut v = 0.0;
                if self.has_auctions {
                    v += 0.95;
                }
                if self.has_tournaments {
                    v += 0.30;
                }
                if self.has_markets {
                    v += 0.25;
                    if purse_stones >= 200.0 {
                        v += 0.20;
                    }
                }
                v
            }
            "seek_master_or_dao_lu" => {
                let no_master = person.master_id.as_deref().is_none_or(str::is_empty);
                let no_partner = person.spouse_id.as_deref().is_none_or(str::is_empty)
                    && person.marital_status.as_deref() != Some("married");
                let mut v = if no_master || no_partner { 0.55 } else { 0.0 };
                if sect_id.is_empty() && self.has_sects {
                    v += 0.35;
                }
                if self.has_tournaments {
                    v += 0.35;
                }
                if self.has_auctions {
                    v += 0.20;
                }
                v
            }
            "flee_danger" => {
                let mut v = 0.0;
                if !cur_reg.is_empty() && self.crisis_regions.contains_key(cur_reg) {
                    v += 0.75;
                }
                if !cur_reg.is_empty() && self.war_regions.contains_key(cur_reg) {
                    v += 0.40;
                }
                let pd = self.place_danger.get(cur_place).copied().unwrap_or(1);
                if pd >= person.realm_index + 3 {
                    v += 0.45;
                }
                if injured {
                    v += 0.50;
                }
                if dao_inj.severity > 0.0 {
                    v += 0.45;
                }
                v
            }
            "wander_for_fate" => {
                let mut v = 0.0;
                if self.has_secret_realms || self.has_relics {
                    v += 0.30;
                }
                if sect_id.is_empty() {
                    v += 0.30;
                }
                let cq = self.place_qi.get(cur_place).copied().unwrap_or(1.0);
                if cq < self.median_qi {
                    v += 0.25;
                }
                v
            }
            "cultivate_diligently" => {
                let cq = self.place_qi.get(cur_place).copied().unwrap_or(1.0);
                let mut v = 0.20;
                if cq >= self.top_qi_85 {
                    v += 0.65;
                } else if cq >= self.median_qi {
                    v += 0.35;
                }
                if !cur_reg.is_empty()
                    && (self.crisis_regions.contains_key(cur_reg)
                        || self.war_regions.contains_key(cur_reg))
                {
                    v -= 0.25;
                }
                if dao_inj.severity > 0.0 {
                    v += 0.45;
                }
                if !sect_id.is_empty()
                    && let Some(hq) = self.sect_hq.get(sect_id)
                    && !cur_place.is_empty()
                {
                    if cur_place == hq {
                        v += 0.50;
                    } else {
                        return 0.0;
                    }
                }
                if (chosen || war_elder) && near_hotspot && dao_inj.severity <= 0.0 {
                    v = 0.0;
                }
                v
            }
            _ => 0.0,
        };
        // T-073: Priority agency hooks for sculpted chosen ones and warring elders + Dao injury caution.
        if chosen {
            match goal_id {
                "explore_secret_realm" | "seek_breakthrough" | "seek_treasure" | "hunt_rival" => {
                    raw += 0.75;
                }
                "trade_or_auction" if self.has_auctions => raw += 0.45,
                _ => {}
            }
        }
        if war_elder {
            match goal_id {
                "serve_sect" => raw += 1.05,
                "hunt_rival" => raw += 0.75,
                _ => {}
            }
        }
        if dao_inj.severity > 0.0 && matches!(goal_id, "explore_secret_realm" | "hunt_rival") {
            raw -= 0.35;
        }
        gmath::clamp_f64(raw, 0.0, 2.5)
    }
}
