//! Unlocked Đạo preparation choices (`RC15-5A-59`; `dao_way.gd:3743-3910`).

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::DataVal;

use crate::actions::ActionCtx;

/// One preparation choice the character's open Way nodes unlock.
pub(super) struct PrepChoice {
    mode: String,
    min: i64,
    max: i64,
    max_picks: usize,
    options: Vec<String>,
}

impl PrepChoice {
    /// Reads a wire value as this choice's kind: a number, one option, or a comma list of options.
    pub(super) fn parse(&self, raw: &str) -> Result<Value, String> {
        if raw == "default" {
            return Ok(match self.mode.as_str() {
                "int_range" => json!(self.min),
                "multi" => json!([]),
                _ => json!(self.options.first().cloned().unwrap_or_default()),
            });
        }
        let known = |o: &str| self.options.is_empty() || self.options.iter().any(|x| x == o);
        match self.mode.as_str() {
            "int_range" => {
                let n = raw
                    .parse::<i64>()
                    .map_err(|_| "expects a whole number".to_owned())?;
                if (self.min..=self.max).contains(&n) {
                    Ok(json!(n))
                } else {
                    Err(format!("{n} is outside {}..{}", self.min, self.max))
                }
            }
            "multi" => {
                let mut picks: Vec<&str> = Vec::new();
                for o in raw.split(',').map(str::trim).filter(|s| !s.is_empty()) {
                    if !known(o) {
                        return Err(format!("unknown option '{o}'"));
                    }
                    if !picks.contains(&o) {
                        picks.push(o);
                    }
                }
                if picks.len() > self.max_picks {
                    return Err(format!("at most {} picks", self.max_picks));
                }
                Ok(json!(picks))
            }
            _ if known(raw) => Ok(json!(raw)),
            _ => Err(format!("unknown option '{raw}'")),
        }
    }
}

/// Finds the preparation choice `slot`, or `None` when it is unknown or still locked.
pub(super) fn unlocked_prep_choice(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    slot: &str,
) -> Option<PrepChoice> {
    let (gd, person) = (ctx.game_data?, ctx.db.people.get(pid)?);
    let d = gd
        .dao_prep_choices
        .iter()
        .find(|d| !slot.is_empty() && d.get("id").and_then(DataVal::as_str) == Some(slot))?;
    let state = crate::views::dao::way_state_from_person(person, ctx.db);
    let held = match ctx.way_catalog {
        Some(c) => sim_rules::dao::way::held_effects(c, &state),
        None => {
            let c = sim_rules::dao::way::DaoWayCatalog::from_game_data_unchecked(gd);
            sim_rules::dao::way::held_effects(&c, &state)
        }
    };
    let has = |e: Option<&str>| e.is_some_and(|e| held.iter().any(|h| h == e));
    let text = |k: &str| d.get(k).and_then(DataVal::as_str).filter(|s| !s.is_empty());
    if text("requires_effect").is_some() && !has(text("requires_effect")) {
        return None;
    }
    let num = |k: &str| d.get(k).and_then(DataVal::as_i64);
    let raised = has(text("cap_raise_effect"))
        || d.get("cap_raise_effects")
            .and_then(DataVal::as_list)
            .is_some_and(|l| l.iter().any(|e| has(e.as_str())))
        || (slot == "vuc_rules" && has(Some("Within My Domain, I Decide")));
    let (mut max, mut max_picks) = (num("max").unwrap_or(0), num("max_picks").unwrap_or(1));
    let mode = text("mode").unwrap_or("single").to_owned();
    if raised && let Some(cap) = num("cap_raise_to").or_else(|| num("cap_raise_max")) {
        if mode == "int_range" {
            max = max.max(cap);
        } else {
            max_picks = max_picks.max(cap);
        }
    }
    Some(PrepChoice {
        mode,
        min: num("min").unwrap_or(0),
        max,
        max_picks: usize::try_from(max_picks).unwrap_or(1),
        options: d
            .get("options")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default(),
    })
}
