//! Template-backed quest `"artifact"` and `"cong_phap"` reward item builders (`RC16-4B-P1-14`).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId};
use sim_data::{
    CongPhapTemplateDef, DataVal, GameData, ItemAbilityEntry, ItemBonusEntry, ItemRecord,
};
use sim_state::WorldDb;

use crate::events::effects_artifact::{AuthoredArtifactSpec, build_authored_artifact_item};
use crate::quests::rewards::data_val_to_json;

const BASE_ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Request payload for minting a real learnable `"cong_phap"` manual (`RC16-4B-P1-14`).
pub(crate) struct CongPhapRewardReq<'a> {
    pub(crate) actor_id: PersonId,
    pub(crate) quest_id: &'a str,
    pub(crate) quest_kind: &'a str,
    pub(crate) stage_idx: Option<u32>,
    pub(crate) fallback_title: &'a str,
    pub(crate) target_rarity: i64,
    pub(crate) realm: i64,
    pub(crate) above_cap: bool,
    pub(crate) value_override: Option<f64>,
}

/// Request payload for minting a legendary `"above_cap_item"` artifact (`RC16-4B-P1-14`).
pub(crate) struct AboveCapArtifactReq<'a> {
    pub(crate) actor_id: PersonId,
    pub(crate) quest_kind: &'a str,
    pub(crate) title: &'a str,
    pub(crate) target_rarity: i64,
    pub(crate) realm: i64,
}

/// Request payload for minting a Formula A stage-reward artifact (`RC16-4B-P1-14`).
pub(crate) struct StageArtifactReq {
    pub(crate) actor_id: PersonId,
    pub(crate) stage_idx: u32,
    pub(crate) item_val: f64,
    pub(crate) quest_realm: i64,
    pub(crate) cap: i64,
}

/// Request payload for minting a legendary `"above_cap_item"` (`RC16-4B-P1-14`).
pub(crate) struct AboveCapQuestReq<'a> {
    pub(crate) actor_id: PersonId,
    pub(crate) quest_id: &'a str,
    pub(crate) quest_kind: &'a str,
    pub(crate) title: &'a str,
    pub(crate) rare: &'a Value,
    pub(crate) cap: i64,
    pub(crate) realm: i64,
}

/// Mints a real stat-bearing artifact for a Formula A stage reward (`RC16-4B-P1-14`),
/// preserving exact budgeted `value` without stamping `"quest_id"` (`P1-ST12`).
pub(crate) fn mint_stage_artifact_item(
    db: &mut WorldDb,
    req: &StageArtifactReq,
    rng: &mut GodotPcg32,
) -> Option<ItemId> {
    let cached = crate::data_cache::get_cached_story_data();
    let gd: Option<&GameData> = cached.as_deref().map(|c| &c.facts.rules);
    let tier = req.quest_realm.clamp(0, 4);
    let grade = (req.cap - 1).clamp(1, 4);
    let spec = AuthoredArtifactSpec {
        tier: Some(tier),
        grade: Some(grade),
        ..AuthoredArtifactSpec::default()
    };
    let iid = build_authored_artifact_item(db, gd, rng, req.actor_id, &spec, tier)?;
    if let Some(it) = db.items.get_mut(iid) {
        it.rarity = Some(req.cap.clamp(1, 6));
        it.value = Some(req.item_val.floor().max(1.0));
        it.extras
            .insert("quest_stage".to_owned(), json!(req.stage_idx));
    }
    Some(iid)
}

/// Mints a real stat-bearing legendary `"above_cap_item"` artifact (`RC16-4B-P1-14`)
/// without stamping `"quest_id"` (`P1-ST12`).
pub(crate) fn mint_above_cap_artifact_item(
    db: &mut WorldDb,
    req: &AboveCapArtifactReq<'_>,
    rng: &mut GodotPcg32,
) -> Option<ItemId> {
    let cached = crate::data_cache::get_cached_story_data();
    let gd: Option<&GameData> = cached.as_deref().map(|c| &c.facts.rules);
    let tier = req.realm.clamp(0, 4);
    let grade = (req.target_rarity - 1).clamp(2, 4);
    let spec = AuthoredArtifactSpec {
        tier: Some(tier),
        grade: Some(grade),
        name_en: (!req.title.is_empty()).then_some(req.title),
        ..AuthoredArtifactSpec::default()
    };
    let iid = build_authored_artifact_item(db, gd, rng, req.actor_id, &spec, tier)?;
    let floor_val = 220.0 * (1.0 + req.realm.max(0) as f64);
    if let Some(it) = db.items.get_mut(iid) {
        it.rarity = Some(req.target_rarity.clamp(1, 6));
        it.value = Some(it.value.unwrap_or(0.0).max(floor_val));
        it.extras.insert("above_cap".to_owned(), Value::Bool(true));
        if !req.quest_kind.is_empty() {
            it.extras.insert(
                "quest_kind".to_owned(),
                Value::String(req.quest_kind.to_owned()),
            );
        }
    }
    Some(iid)
}

fn parse_bonuses(list: &[DataVal]) -> Option<Vec<ItemBonusEntry>> {
    let out: Vec<ItemBonusEntry> = list
        .iter()
        .filter_map(|v| {
            let stat = v
                .get("stat")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())?
                .to_owned();
            let value = v.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            Some(ItemBonusEntry { stat, value })
        })
        .collect();
    (!out.is_empty()).then_some(out)
}

fn parse_abilities(list: &[DataVal]) -> Option<Vec<ItemAbilityEntry>> {
    let out: Vec<ItemAbilityEntry> = list
        .iter()
        .filter_map(|v| {
            let ability_id = v
                .get("ability_id")
                .or_else(|| v.get("id"))
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())?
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
        .collect();
    (!out.is_empty()).then_some(out)
}

fn infer_cong_phap_element(tpl: &CongPhapTemplateDef, rng: &mut GodotPcg32) -> String {
    if let Some(el) = tpl
        .origin
        .get("element")
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
    {
        return el.to_owned();
    }
    for el in BASE_ELEMENTS {
        if tpl.id.contains(el) {
            return el.to_owned();
        }
    }
    BASE_ELEMENTS[rng.rand_bounded(BASE_ELEMENTS.len() as u32) as usize].to_owned()
}

/// Mints a real learnable `"cong_phap"` manual from `items_cong_phap.templates` (`RC16-4B-P1-14`).
pub(crate) fn mint_cong_phap_reward_item(
    db: &mut WorldDb,
    req: &CongPhapRewardReq<'_>,
    rng: &mut GodotPcg32,
) -> Option<ItemId> {
    let iid = ItemId::from_u32(db.alloc_id("items"))?;
    let target_tier = req.realm.clamp(0, 3) as u32;
    let picked = crate::data_cache::get_cached_story_data().and_then(|cached| {
        let all: Vec<&CongPhapTemplateDef> = cached
            .facts
            .rules
            .items_cong_phap
            .templates
            .iter()
            .map(|(_, _, t)| t)
            .collect();
        if all.is_empty() {
            return None;
        }
        let exact: Vec<&CongPhapTemplateDef> = all
            .iter()
            .copied()
            .filter(|t| t.tier == target_tier)
            .collect();
        let pool = if !exact.is_empty() {
            exact
        } else {
            let le: Vec<&CongPhapTemplateDef> = all
                .iter()
                .copied()
                .filter(|t| t.tier <= target_tier)
                .collect();
            if le.is_empty() { all } else { le }
        };
        Some(pool[rng.rand_bounded(pool.len() as u32) as usize].clone())
    });

    let mut extras = OrdMap::new();
    if req.above_cap {
        extras.insert("above_cap".to_owned(), Value::Bool(true));
    }
    extras.insert(
        "quest_id".to_owned(),
        Value::String(req.quest_id.to_owned()),
    );
    if !req.quest_kind.is_empty() {
        extras.insert(
            "quest_kind".to_owned(),
            Value::String(req.quest_kind.to_owned()),
        );
    }
    if let Some(st) = req.stage_idx {
        extras.insert("quest_stage".to_owned(), json!(st));
    }
    let val = req
        .value_override
        .map(|v| v.floor().max(1.0))
        .unwrap_or_else(|| 220.0 * (1.0 + req.realm.max(0) as f64));

    let rec = if let Some(tpl) = picked {
        let elem = infer_cong_phap_element(&tpl, rng);
        let passives = (!tpl.passives.is_empty())
            .then(|| Value::Array(tpl.passives.iter().map(data_val_to_json).collect()));
        let effects = (!tpl.effects.is_empty())
            .then(|| Value::Array(tpl.effects.iter().map(data_val_to_json).collect()));
        let names = (!matches!(tpl.names, DataVal::Null)).then(|| data_val_to_json(&tpl.names));
        let seal_clusters = (!tpl.seal_clusters.is_empty())
            .then(|| Value::Array(tpl.seal_clusters.iter().map(data_val_to_json).collect()));
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(req.actor_id.to_string()),
            kind: Some("cong_phap".to_owned()),
            template_id: Some(tpl.id.clone()),
            tech_id: Some(tpl.id.clone()),
            tech_kind: (!tpl.tech_kind.is_empty()).then_some(tpl.tech_kind),
            name: Some(tpl.name),
            names,
            element: Some(elem),
            tier: Some(i64::from(tpl.tier)),
            rarity: Some(req.target_rarity.clamp(1, 6)),
            bonuses: parse_bonuses(&tpl.bonuses),
            abilities: parse_abilities(&tpl.abilities),
            passives,
            effects,
            seal_clusters,
            qty: Some(1.0),
            value: Some(val),
            extras,
            ..ItemRecord::default()
        }
    } else {
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(req.actor_id.to_string()),
            kind: Some("cong_phap".to_owned()),
            name: Some(if req.fallback_title.is_empty() {
                "Cultivation Manual".to_owned()
            } else {
                req.fallback_title.to_owned()
            }),
            tier: Some(i64::from(target_tier)),
            rarity: Some(req.target_rarity.clamp(1, 6)),
            qty: Some(1.0),
            value: Some(val),
            extras,
            ..ItemRecord::default()
        }
    };
    db.upsert_item(iid, rec);
    Some(iid)
}

/// Dispatches legendary `"above_cap_item"` minting for `"artifact"`, `"cong_phap"`, or fallback kinds (`RC16-4B-P1-14`).
pub(crate) fn mint_above_cap_quest_item(db: &mut WorldDb, req: &AboveCapQuestReq<'_>) {
    let item_class = req
        .rare
        .get("item_class")
        .or_else(|| req.rare.get("kind"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("artifact");
    let target_rarity = req
        .rare
        .get("rarity")
        .and_then(Value::as_i64)
        .unwrap_or(req.cap)
        .clamp(1, req.cap);
    let explicit_name = req
        .rare
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("");
    let seed = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("seed"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let mut rng = GodotPcg32::keyed(
        seed,
        &format!("quest_above_cap:{}:{item_class}", req.quest_id),
    );
    if item_class == "artifact" {
        let areq = AboveCapArtifactReq {
            actor_id: req.actor_id,
            quest_kind: req.quest_kind,
            title: explicit_name,
            target_rarity,
            realm: req.realm,
        };
        let _ = mint_above_cap_artifact_item(db, &areq, &mut rng);
        return;
    }
    if item_class == "cong_phap" {
        let fallback = if !explicit_name.is_empty() {
            explicit_name
        } else if !req.title.is_empty() {
            req.title
        } else {
            "Legendary Manual"
        };
        let creq = CongPhapRewardReq {
            actor_id: req.actor_id,
            quest_id: req.quest_id,
            quest_kind: req.quest_kind,
            stage_idx: None,
            fallback_title: fallback,
            target_rarity,
            realm: req.realm,
            above_cap: true,
            value_override: None,
        };
        let _ = mint_cong_phap_reward_item(db, &creq, &mut rng);
        return;
    }
    let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
        return;
    };
    let item_name = if !explicit_name.is_empty() {
        explicit_name
    } else if !req.title.is_empty() {
        req.title
    } else {
        "Legendary Relic"
    };
    let mut extras = OrdMap::new();
    extras.insert("above_cap".to_owned(), Value::Bool(true));
    extras.insert(
        "quest_id".to_owned(),
        Value::String(req.quest_id.to_owned()),
    );
    if !req.quest_kind.is_empty() {
        extras.insert(
            "quest_kind".to_owned(),
            Value::String(req.quest_kind.to_owned()),
        );
    }
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(req.actor_id.to_string()),
            kind: Some(item_class.to_owned()),
            name: Some(item_name.to_owned()),
            rarity: Some(target_rarity),
            tier: Some((req.realm + 1).clamp(1, 5)),
            grade: Some(4),
            qty: Some(1.0),
            value: Some(220.0 * (1.0 + req.realm.max(0) as f64)),
            extras,
            ..ItemRecord::default()
        },
    );
}
