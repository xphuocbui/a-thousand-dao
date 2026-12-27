//! Tribulation reward materialization and technique template conversion helpers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};

use crate::actions::{ActionCtx, ack, err, has_pending_value};
use crate::views::resolve_person_id;

pub(super) fn choose_tribulation_reward_inner(reward_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if !has_pending_value(&ctx.session.pending_tribulation_reward) {
        ctx.session.pending_tribulation_reward = Value::Null;
        return err("no_tribulation_reward", "No tribulation reward is waiting.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let pending = ctx.session.pending_tribulation_reward.clone();
    let Some(arr) = pending.get("choices").and_then(Value::as_array) else {
        return err(
            "invalid_reward",
            "Pending tribulation reward has no choices.",
        );
    };
    if arr.is_empty() {
        return err(
            "invalid_reward",
            "Pending tribulation reward has no choices.",
        );
    }
    let chosen = if let Ok(idx) = reward_id.trim().parse::<usize>() {
        arr.get(idx).cloned()
    } else {
        arr.iter()
            .find(|c| {
                c.get("reward_id").and_then(Value::as_str) == Some(reward_id)
                    || c.get("template").and_then(Value::as_str) == Some(reward_id)
            })
            .cloned()
    };
    let Some(choice) = chosen else {
        return err(
            "invalid_reward",
            format!("Unknown tribulation reward '{reward_id}'."),
        );
    };
    let (tpl, resolved_name, qty) =
        match materialize_tribulation_reward(pid, reward_id, &choice, ctx) {
            Ok(res) => res,
            Err((code, msg)) => return err(code, msg),
        };
    ctx.session.pending_tribulation_reward = Value::Null;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("last_trib_reward".to_owned(), Value::String(tpl));
    }
    ack(
        "choose_tribulation_reward",
        format!("claimed tribulation reward {resolved_name} x{qty:.0}"),
    )
}

pub(super) fn materialize_tribulation_reward(
    pid: PersonId,
    reward_id: &str,
    choice: &Value,
    ctx: &mut ActionCtx<'_>,
) -> Result<(String, String, f64), (&'static str, String)> {
    let kind = choice
        .get("kind")
        .and_then(Value::as_str)
        .unwrap_or("treasure");
    let tpl = choice
        .get("template")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(reward_id);
    let qty = choice
        .get("qty")
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1) as f64;
    let rarity = choice.get("rarity").and_then(Value::as_i64).unwrap_or(3);
    let quality = choice.get("quality").and_then(Value::as_i64);
    let age = choice.get("age").and_then(Value::as_f64);
    let tier = choice.get("tier").and_then(Value::as_i64);
    let label = choice
        .get("label")
        .and_then(Value::as_str)
        .unwrap_or(tpl)
        .to_owned();

    let Some(gd) = ctx.game_data else {
        return Err((
            "game_data_not_loaded",
            "reward materialization requires GameData".to_owned(),
        ));
    };
    let mut item = ItemRecord {
        owner_id: Some(pid.to_string()),
        kind: Some(kind.to_owned()),
        template_id: Some(tpl.to_owned()),
        qty: Some(qty),
        rarity: Some(rarity),
        ..ItemRecord::default()
    };
    match kind {
        "treasure" => {
            let Some(t) = gd.items_treasures.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown treasure template '{tpl}'."),
                ));
            };
            item.name = Some(t.name.clone());
            item.value = Some(t.base_value);
            if let Some(wid) = choice
                .get("way_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                item.extras
                    .insert("way_id".to_owned(), Value::String(wid.to_owned()));
            }
        }
        "cong_phap" => {
            let Some(cp) = gd.items_cong_phap.templates.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown technique manual '{tpl}'."),
                ));
            };
            item.kind = Some("cong_phap".to_owned());
            item.name = Some(cp.name.clone());
            item.tech_id = Some(cp.id.clone());
            item.tier = Some(i64::from(cp.tier));
            item.value = Some(200.0 * f64::from(cp.tier.max(1)));
        }
        "way" => {
            let way_id = choice
                .get("way_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(tpl);
            if gd.dao_ways.get_by_key(way_id).is_none() {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown Dao Way '{way_id}'."),
                ));
            }
            let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
            // IC-08 / RC5A-P1-02: emit canonical `offers` + `way_id` and leave
            // `person.extras["pending_breakthrough_followup"]` intact for `host_commands.rs`
            // to drain once `WayApply` resolves the glimpse.
            ctx.session.pending_way_glimpse = json!({
                "slot_key": "tribulation_reward",
                "realm": realm_idx,
                "source_event": format!("tribulation_reward:{way_id}"),
                "fixed_offer": true,
                "way_id": way_id,
                "offer": [way_id],
                "offers": [way_id],
            });
            return Ok((way_id.to_owned(), label, 1.0));
        }
        "material" => {
            let Some(m) = gd.items_materials.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown material template '{tpl}'."),
                ));
            };
            item.name = Some(m.name.clone());
            item.value = Some(m.base_value);
            if !m.element.is_empty() {
                item.element = Some(m.element.clone());
            }
        }
        "herb" => {
            let Some(h) = gd.items_herbs.herbs.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown herb template '{tpl}'."),
                ));
            };
            item.name = Some(h.name.clone());
            item.value = Some(h.base_value);
            item.age = Some(age.unwrap_or(h.mature_years));
            if !h.element.is_empty() {
                item.element = Some(h.element.clone());
            }
        }
        "pill" => {
            let Some(r) = gd.items_recipes.recipes.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown pill template '{tpl}'."),
                ));
            };
            item.name = Some(r.name.clone());
            item.value = Some(r.price);
            item.quality = Some(json!(quality.unwrap_or(0)));
        }
        "talisman" => {
            // S11-P0-4: `ingest_domain.rs` strips `"talismans"` out of `config` into `.talismans`.
            let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown talisman template '{tpl}'."),
                ));
            };
            item.name = Some(if tdef.name.is_empty() {
                label.clone()
            } else {
                tdef.name.clone()
            });
            item.value = Some(
                tdef.fields
                    .get("base_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0),
            );
            item.tier = tier.or_else(|| tdef.fields.get("fixed_tier").and_then(DataVal::as_i64));
        }
        "artifact" => {
            if let Some(n) = gd.named_items.get_by_key(tpl) {
                // RC15-5A-41: keep every combat and metadata field of the named artifact.
                crate::actions::refining::hydrate_named_item_fields(&mut item, n);
                item.tier = tier.or(Some(i64::from(n.grade)));
                item.value = Some(800.0 * (i64::from(n.grade).max(1) as f64));
            } else if gd.combat_bases.get_by_key(tpl).is_some()
                || gd
                    .items_artifacts
                    .bases
                    .iter()
                    .any(|b| b.get("id").and_then(DataVal::as_str) == Some(tpl))
            {
                let g = choice.get("grade").and_then(Value::as_i64).unwrap_or(2);
                let t = tier.unwrap_or(rarity.clamp(0, 4));
                item.name = Some(label.clone());
                item.base = Some(tpl.to_owned());
                item.grade = Some(g);
                item.tier = Some(t);
                item.value = Some(300.0 * (t.max(1) as f64));
            } else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown artifact template '{tpl}'."),
                ));
            }
        }
        _ => {
            return Err((
                "unknown_reward_kind",
                format!("Unknown reward kind '{kind}'."),
            ));
        }
    }
    let resolved_name = item.name.clone().unwrap_or(label);
    if !crate::actions::can_alloc_table_ids(ctx.db, "items", 1) {
        return Err(("alloc_failed", "item ID allocation failed".to_owned()));
    }
    let raw_iid = ctx.db.alloc_id("items");
    if let Some(iid) = ItemId::from_u32(raw_iid) {
        item.id = iid.to_string();
        ctx.db.upsert_item(iid, item);
    }
    Ok((tpl.to_owned(), resolved_name, qty))
}

pub(crate) fn build_tech_def_from_template(
    tpl: &sim_data::CongPhapTemplateDef,
    adapted_copy: bool,
) -> sim_data::records_entities::PersonTechDefRecord {
    use sim_combat::compiler::constants::data_val_to_json;
    let names = tpl
        .names
        .as_list()
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let layers = tpl.layers.as_i64().unwrap_or(6).max(1);
    let abilities = tpl
        .abilities
        .iter()
        .filter_map(|ab| {
            let aid = ab.get("ability_id").and_then(DataVal::as_str)?.to_owned();
            let ul = ab
                .get("unlock_layer")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            Some(sim_data::records_entities::ItemAbilityEntry {
                ability_id: aid,
                unlock_layer: ul,
            })
        })
        .collect();
    let bonuses = tpl
        .bonuses
        .iter()
        .filter_map(|bn| {
            let stat = bn.get("stat").and_then(DataVal::as_str)?.to_owned();
            let value = bn.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            Some(sim_data::records_entities::ItemBonusEntry { stat, value })
        })
        .collect();
    let passives =
        (!tpl.passives.is_empty()).then(|| tpl.passives.iter().map(data_val_to_json).collect());
    sim_data::records_entities::PersonTechDefRecord {
        tech_id: tpl.id.clone(),
        name: tpl.name.clone(),
        tier: i64::from(tpl.tier),
        tier_name: String::new(),
        tech_kind: tpl.tech_kind.clone(),
        layers,
        names,
        origin: "manual".to_owned(),
        adapted_copy,
        abilities,
        bonuses,
        effects: tpl.effects.iter().map(data_val_to_json).collect(),
        passives,
        seal_clusters: tpl.seal_clusters.iter().map(data_val_to_json).collect(),
    }
}

/// Inputs for F6 post-tribulation Spirit Beast injury & Spirit Insect swarm attrition (`RC14-5A-45`).
pub(super) struct TribCompanionOutcomeArgs<'a> {
    pub gd: &'a sim_data::GameData,
    pub pid: PersonId,
    pub sheet: &'a sim_rules::character::stat_sheet::StatSheet,
    pub game_seed: i64,
    pub tk_id: i64,
    pub survived: bool,
    pub end_hp_frac: f64,
}

/// Applies F6 post-tribulation Spirit Beast injury & Spirit Insect swarm attrition
/// (`beast_keeper.gd:2195-2296`, `RC14-5A-45`).
pub(super) fn apply_tribulation_companion_outcomes(
    args: &TribCompanionOutcomeArgs<'_>,
    db: &mut sim_state::WorldDb,
) {
    let TribCompanionOutcomeArgs {
        gd,
        pid,
        sheet,
        game_seed,
        tk_id,
        survived,
        end_hp_frac,
    } = *args;
    let outcome = if !survived {
        "loss"
    } else if end_hp_frac < 0.35 {
        "narrow_win"
    } else {
        return;
    };
    let vit_pct = sheet.total("companion_health_pct").max(0.0);
    let v_mit = 1.0 / (1.0 + vit_pct / 100.0);
    let base_inj = gd
        .creatures_linh_thu
        .config
        .get("base_injure")
        .and_then(|m| m.get(outcome))
        .and_then(DataVal::as_f64)
        .unwrap_or(if outcome == "loss" { 0.75 } else { 0.25 });
    let max_inj = gd
        .creatures_linh_thu
        .config
        .get("max_injure_chance")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.9);
    let p_inj = (base_inj * v_mit).clamp(0.0, max_inj);
    let inj_dur = gd
        .creatures_linh_thu
        .config
        .get("injured_combat_seasons")
        .and_then(DataVal::as_i64)
        .unwrap_or(4)
        .max(1);
    let base_loss = gd
        .creatures_linh_trung
        .config
        .get("base_loss")
        .and_then(|m| m.get(outcome))
        .and_then(DataVal::as_f64)
        .unwrap_or(if outcome == "loss" { 0.30 } else { 0.08 });
    let max_loss = gd
        .creatures_linh_trung
        .config
        .get("max_loss_rate")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    let loss_rate = (base_loss * v_mit).clamp(0.0, max_loss);

    let owner_str = pid.to_string();
    let mut beast_ids: Vec<String> = db
        .people
        .get(pid)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| {
                    v.as_str()
                        .or_else(|| v.get("id").and_then(Value::as_str))
                        .map(str::to_owned)
                })
                .collect()
        })
        .unwrap_or_default();
    beast_ids.sort();
    beast_ids.dedup();
    if p_inj > 0.0 {
        for bid_s in beast_ids {
            let Ok(bid) = bid_s.parse::<PersonId>() else {
                continue;
            };
            let active = db.people.get(bid).is_some_and(|b| {
                b.alive
                    && b.owner_id.as_deref() == Some(owner_str.as_str())
                    && b.active_in_combat.unwrap_or(true)
            });
            if !active {
                continue;
            }
            let skey = format!("{game_seed}:tribulation_beast_injury:{tk_id}:{bid_s}");
            let mut rng = sim_core::GodotPcg32::keyed_str(&skey);
            if f64::from(rng.randf()) < p_inj
                && let Some(b) = db.people.get_mut(bid)
            {
                b.injured_seasons = Some(b.injured_seasons.unwrap_or(0).max(inj_dur));
                b.injured_this_season = Some(true);
            }
        }
    }
    if loss_rate > 0.0
        && let Some(p) = db.people.get_mut(pid)
        && let Some(cols) = p.insect_colonies.as_mut().and_then(Value::as_array_mut)
    {
        for col in cols {
            let Some(obj) = col.as_object_mut() else {
                continue;
            };
            let mode = obj.get("mode").and_then(Value::as_str).unwrap_or("active");
            if mode == "dormant" {
                continue;
            }
            // RC15-5A-18: colony readers prefer `population`; keep both spellings in step.
            let before = obj
                .get("population")
                .or_else(|| obj.get("count"))
                .and_then(Value::as_i64)
                .unwrap_or(1)
                .max(1);
            let deploy = obj
                .get("deploy_count")
                .and_then(Value::as_i64)
                .unwrap_or(before)
                .clamp(0, before);
            if deploy > 0 && before > 1 {
                let lost = ((deploy as f64) * loss_rate).floor().max(0.0) as i64;
                if lost > 0 {
                    let after = (before - lost).max(1);
                    obj.insert("population".to_owned(), json!(after));
                    obj.insert("count".to_owned(), json!(after));
                    obj.insert("deploy_count".to_owned(), json!(deploy.min(after)));
                }
            }
        }
    }
}

/// Materializes up to 2 distinct highest-wave Ascension rewards tagged `ascension_heirloom: true`
/// so Continue-mode heir estate settlement preserves them (`game_session.gd:9208-9254`, `RC14-5A-45`).
pub(super) fn escrow_ascension_victory_rewards(
    pid: PersonId,
    drawn: &[&sim_data::TribulationBossDef],
    ctx: &mut ActionCtx<'_>,
) {
    let choices = sim_combat::tribulation_rules::reward_choices_from_bosses(drawn);
    let mut seen = std::collections::BTreeSet::new();
    let mut escrowed = 0_usize;
    let p_str = pid.to_string();
    for ch in choices.iter().rev() {
        if escrowed >= 2 {
            break;
        }
        if ch.kind == "way" {
            continue;
        }
        let ck = format!("{}:{}", ch.kind, ch.template);
        if ck == ":" || !seen.insert(ck) {
            continue;
        }
        let before_ids: std::collections::BTreeSet<u32> = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .map(|id| id.as_u32())
            .collect();
        let choice_val = json!({
            "reward_id": ch.reward_id,
            "kind": ch.kind,
            "template": ch.template,
            "qty": ch.qty,
            "rarity": ch.rarity,
            "quality": ch.quality,
            "age": ch.age,
            "tier": ch.tier,
            "way_id": ch.way_id,
            "label": ch.label,
            "summary": ch.summary,
        });
        if materialize_tribulation_reward(pid, &ch.reward_id, &choice_val, ctx).is_ok() {
            let new_ids: Vec<ItemId> = ctx
                .db
                .items_by_owner(&p_str)
                .iter()
                .copied()
                .filter(|id| !before_ids.contains(&id.as_u32()))
                .collect();
            for iid in new_ids {
                if let Some(it) = ctx.db.items.get_mut(iid) {
                    it.extras
                        .insert("ascension_heirloom".to_owned(), Value::Bool(true));
                }
            }
            escrowed += 1;
        }
    }
}
