//! Combat-talisman and Phù Bảo slotting (`RC5A-P1-18`, `RC15-5A-09`, `RC15-5A-30`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::DataVal;

use crate::actions::refining::{clear_slotted_talismans, remove_slotted_talisman_at};
use crate::actions::{ActionCtx, ack, err, item_template_id, parse_item_id};

pub(super) fn handle_slot_talisman(
    pid: sim_core::PersonId,
    template_id: &str,
    target_item_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    // Support explicit unslot verb (`template_id` empty, `"unslot"`, or `"clear"`) for BOTH
    // regular combat talismans AND Phù Bảo (`RC5A-P1-18`).
    if template_id.is_empty() || matches!(template_id, "unslot" | "clear") {
        let target_clean = target_item_id.map(str::trim).filter(|s| !s.is_empty());
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut removed_any = false;
            if let Some(tid) = target_clean {
                let pb_matches = p.slotted_phu_bao.as_ref().is_some_and(|pb| {
                    pb.get("item_id").and_then(Value::as_str) == Some(tid)
                        || pb.get("template_id").and_then(Value::as_str) == Some(tid)
                        || pb.as_str() == Some(tid)
                        || tid == "phu_bao"
                });
                if pb_matches {
                    p.slotted_phu_bao = None;
                    removed_any = true;
                }
                while let Some(idx) = p
                    .slotted_talismans
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|l| {
                        l.iter().position(|v| {
                            v.get("item_id").and_then(Value::as_str) == Some(tid)
                                || v.get("template_id").and_then(Value::as_str) == Some(tid)
                                || v.as_str() == Some(tid)
                        })
                    })
                {
                    remove_slotted_talisman_at(p, idx);
                    removed_any = true;
                }
                if !removed_any {
                    return err("not_slotted", "Talisman is not currently slotted.");
                }
            } else {
                clear_slotted_talismans(p);
                p.slotted_phu_bao = None;
            }
        }
        return ack("slot_talisman", "unslotted talisman".to_owned());
    }
    let valid_tpl = ctx.game_data.is_some_and(|gd| {
        gd.crafting_talismans
            .talismans
            .get_by_key(template_id)
            .is_some()
            || template_id == "phu_bao"
    });
    if !valid_tpl {
        return err(
            "unknown_talisman",
            format!("unknown talisman template '{template_id}'"),
        );
    }
    let p_str = pid.to_string();
    let matched_iid = if let Some(iid_s) = target_item_id.map(str::trim).filter(|s| !s.is_empty()) {
        parse_item_id(iid_s).filter(|&iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                let tpl_ok = item_template_id(it) == template_id
                    || (it.is_phu_bao == Some(true) && template_id == "phu_bao");
                it.owner_id.as_deref() == Some(p_str.as_str())
                    && tpl_ok
                    && it.qty.unwrap_or(0.0) > 0.0
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
                    && it.lost != Some(true)
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            })
        })
    } else {
        ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                let tpl_ok = if template_id == "phu_bao" {
                    it.is_phu_bao == Some(true)
                } else {
                    item_template_id(it) == template_id && it.is_phu_bao != Some(true)
                };
                tpl_ok
                    && (it.is_phu_bao == Some(true)
                        || it.kind.as_deref().is_some_and(|k| k.contains("talisman")))
                    && it.qty.unwrap_or(0.0) > 0.0
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
                    && it.lost != Some(true)
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            })
        })
    };
    let Some(slotted_iid) = matched_iid else {
        return err(
            "not_owned",
            format!("You do not own a '{template_id}' talisman."),
        );
    };
    let (is_pb, actual_tpl, pb_charges, item_blind_arm) =
        ctx.db
            .items
            .get(slotted_iid)
            .map_or((false, template_id.to_owned(), 0.0, None), |it| {
                let raw_tpl = item_template_id(it);
                let tpl = if !raw_tpl.is_empty() {
                    raw_tpl.to_owned()
                } else if it.is_phu_bao == Some(true) {
                    "phu_bao".to_owned()
                } else {
                    template_id.to_owned()
                };
                let ba = it
                    .blind_auto_arm
                    .or_else(|| it.extras.get("blind_auto_arm").and_then(Value::as_bool));
                (
                    it.is_phu_bao == Some(true),
                    tpl,
                    it.charges.unwrap_or(0.0),
                    ba,
                )
            });
    if is_pb {
        if pb_charges <= 0.0 {
            return err(
                "spent_phu_bao",
                "Cannot slot a Phù Bảo with 0 charges left.",
            );
        }
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let blind = item_blind_arm
                .or_else(|| {
                    p.extras
                        .get("phu_bao_blind_auto_arm")
                        .and_then(Value::as_bool)
                })
                .unwrap_or(true);
            p.slotted_phu_bao = Some(json!({
                "item_id": slotted_iid.to_string(),
                "template_id": actual_tpl,
                "blind_auto_arm": blind,
            }));
        }
        return ack("slot_talisman", format!("slotted Phù Bảo {slotted_iid}"));
    }
    // RC15-5A-09: only slotted-combat (or dual-use) talismans at or below the bearer's realm.
    if let Some(tdef) = ctx
        .game_data
        .and_then(|gd| gd.crafting_talismans.talismans.get_by_key(&actual_tpl))
    {
        let field_str = |k: &str| tdef.fields.get(k).and_then(DataVal::as_str).unwrap_or("");
        let category = if tdef.category.is_empty() {
            field_str("category")
        } else {
            tdef.category.as_str()
        };
        let dual_use = tdef
            .fields
            .get("dual_use_combat")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        if category != "slotted_combat" && !dual_use {
            return err(
                "invalid_talisman_category",
                format!("'{actual_tpl}' is not a combat talisman."),
            );
        }
        let item_tier = ctx.db.items.get(slotted_iid).and_then(|it| it.tier);
        let realm = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
        if field_str("tier_mode") != "fixed" && item_tier.unwrap_or(0) > realm {
            return err(
                "realm_too_low",
                format!("'{actual_tpl}' is above your cultivation realm."),
            );
        }
    }
    let slot_cap = match (ctx.game_data, ctx.db.people.get(pid)) {
        (Some(gd), Some(p)) => {
            let sh = crate::views::fight::fight_compile::build_full_sheet(
                p,
                ctx.db,
                gd,
                crate::views::fight::fight_compile::CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..crate::views::fight::fight_compile::CompileGraphs::default()
                },
            );
            // RC16-5A-21: honor `"World in a Sleeve"` +1 combat talisman slot parity with
            // `views/fight_compile_talismans.rs:121` and `actions/turn_cult_trib.rs:359`.
            let extra_sleeve = usize::from(
                sh.held_effects()
                    .iter()
                    .any(|ef| sim_rules::dao::base_effect_name(ef) == "World in a Sleeve"),
            );
            (sim_rules::crafting::talismans::fight_stock_cap(Some(&sh), gd).max(1) as usize)
                + extra_sleeve
        }
        (Some(gd), None) => {
            sim_rules::crafting::talismans::fight_stock_cap(None, gd).max(1) as usize
        }
        _ => 3_usize,
    };
    let already_or_full = ctx.db.people.get(pid).map_or((false, 0_usize), |p| {
        let arr = p.slotted_talismans.as_ref().and_then(Value::as_array);
        let len = arr.map_or(0, Vec::len);
        let slotted_str = slotted_iid.to_string();
        let dup = arr.is_some_and(|a| {
            a.iter().any(|v| {
                v.as_str() == Some(actual_tpl.as_str())
                    || v.get("template_id").and_then(Value::as_str) == Some(actual_tpl.as_str())
                    || v.get("item_id").and_then(Value::as_str) == Some(slotted_str.as_str())
            })
        });
        (dup, len)
    });
    if already_or_full.0 {
        return ack("slot_talisman", format!("{actual_tpl} already slotted"));
    }
    if already_or_full.1 >= slot_cap {
        return err(
            "pouch_full",
            format!(
                "Combat talisman pouch is full ({}/{slot_cap}).",
                already_or_full.1
            ),
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut list = p
            .slotted_talismans
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let slot_idx = list.len();
        list.push(json!({
            "slot": slot_idx,
            "item_id": slotted_iid.to_string(),
            "template_id": actual_tpl,
        }));
        p.slotted_talismans = Some(Value::Array(list));
    }
    ack("slot_talisman", format!("slotted {actual_tpl}"))
}
