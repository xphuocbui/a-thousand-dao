//! One-Life Ironman seal, scar & duel win-streak ledger, realm-gap combat omens, and early
//! One-Life Codex/Karma milestone evaluation (`T-029`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{CharacterScarDto, OneLifeMilestoneDto, RealmGapOmenDto};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use super::super::super::Lang;
use super::super::lifecycle_extra::codex_achievement_eligibility_dto;
use super::is_sandbox_latched;

/// Persisted knowledge/extras key storing unlocked early One-Life milestone IDs.
pub(crate) const ONE_LIFE_MILESTONES_KEY: &str = "one_life_milestones_unlocked";
/// Persisted account knowledge key banking One-Life milestone Karma for clean Fated Continue runs (`RC-W6AR4-04`).
pub(crate) const ONE_LIFE_KARMA_BANK_KEY: &str = "one_life_karma_bank";

/// Aggregated Ironman seal, duel streak, and permanent scar ledger for `CharacterView`.
pub(crate) struct IronmanLedgerSummary {
    pub(crate) ironman_one_life: bool,
    pub(crate) duel_win_streak: u32,
    pub(crate) duel_best_streak: u32,
    pub(crate) duel_wins: u32,
    pub(crate) duel_losses: u32,
    pub(crate) scars: Vec<CharacterScarDto>,
}

/// Returns `true` when `person` is the active player in an unbroken One-Life Ironman run (`T-029`).
#[must_use]
pub(crate) fn is_ironman_one_life_intact(
    person: &PersonRecord,
    session: &SessionState,
    db: &WorldDb,
) -> bool {
    (person.is_player || (!session.player_id.is_empty() && person.id == session.player_id))
        && session.playthrough_mode == "one_life"
        && session.playthrough_status != "observer"
        && !session.death_reloaded
        && !session.cheated
        && !is_sandbox_latched(db)
        && !crate::actions::observer::observer_reclaim::is_storyteller_tainted(db)
        && !session.playthrough_id.is_empty()
}

/// Resolves the canonical active storyteller/difficulty preset slug from `WorldDb`.
#[must_use]
pub(crate) fn active_storyteller_preset(db: &WorldDb) -> String {
    let raw = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|m| m.get("preset"))
        .and_then(Value::as_str)
        .or_else(|| {
            db.world
                .w_world_ledgers
                .as_ref()
                .and_then(|m| m.get("storyteller_preset"))
                .and_then(Value::as_str)
        })
        .unwrap_or("standard");
    crate::ticker::helpers_cycles::normalize_storyteller_preset(raw)
        .unwrap_or("standard")
        .to_owned()
}

fn read_u32_extra(person: &PersonRecord, key: &str) -> u32 {
    person
        .extras
        .get(key)
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .map(|v| v.floor().min(f64::from(u32::MAX)) as u32)
        .unwrap_or(0)
}

fn scar_default_label(id: &str, lang: Lang) -> String {
    match id {
        "duel_narrow_escape" => lang.pick(
            "Bloodied Victor's Scar",
            "Sẹo Khổ Chiến Sinh Tử",
            "血战余生痕",
        ),
        "duel_defeat_wound" => lang.pick("Duel Wound Scar", "Thương Tích Bại Trận", "败战旧伤"),
        "qi_deviation" => lang.pick(
            "Qi Deviation Meridian Scar",
            "Kinh Mạch Tẩu Hỏa",
            "走火入魔脉伤",
        ),
        "tribulation_mark" => lang.pick("Heavenly Tribulation Brand", "Lôi Kiếp Ấn Ký", "天劫雷痕"),
        _ => lang.pick("Battle Scar", "Thương Tích Chiến Trận", "旧战疤痕"),
    }
    .to_owned()
}

/// Collects structured scar entries from `person.extras["scars"]` plus fallback ordeal marks.
#[must_use]
pub(crate) fn collect_person_scars(person: &PersonRecord, lang: Lang) -> Vec<CharacterScarDto> {
    let mut out = Vec::new();
    if let Some(arr) = person.extras.get("scars").and_then(Value::as_array) {
        for item in arr {
            let Some(obj) = item.as_object() else {
                continue;
            };
            let id = obj
                .get("id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("battle_scar")
                .to_owned();
            let raw_label = obj
                .get("label")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty());
            let label = match lang {
                Lang::En => raw_label
                    .map(str::to_owned)
                    .unwrap_or_else(|| scar_default_label(&id, lang)),
                Lang::Vi | Lang::Zh => scar_default_label(&id, lang),
            };
            let year = obj
                .get("year")
                .and_then(Value::as_i64)
                .unwrap_or(0)
                .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;
            let source_name = obj
                .get("source_name")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let severity = obj
                .get("severity")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            out.push(CharacterScarDto {
                id,
                label,
                year,
                source_name,
                severity,
            });
        }
    }
    let has_trib_scar = out.iter().any(|s| s.id == "tribulation_mark");
    let trib_count = person
        .tribulation_buffs
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    if !has_trib_scar && trib_count > 0 {
        out.push(CharacterScarDto {
            id: "tribulation_mark".to_owned(),
            label: scar_default_label("tribulation_mark", lang),
            year: 0,
            source_name: None,
            severity: Some("mortal".to_owned()),
        });
    }
    out
}

/// Builds the Ironman seal, duel streak, and scar ledger for `CharacterView` (`T-029`).
#[must_use]
pub(crate) fn collect_character_ironman_ledger(
    person: &PersonRecord,
    session: &SessionState,
    db: &WorldDb,
    lang: Lang,
) -> IronmanLedgerSummary {
    let ironman_one_life = is_ironman_one_life_intact(person, session, db);
    let duel_win_streak = read_u32_extra(person, "win_streak");
    let duel_best_streak = read_u32_extra(person, "best_win_streak").max(duel_win_streak);
    let mem_wins = person
        .memories
        .iter()
        .filter(|m| m.get("kind").and_then(Value::as_str) == Some("duel_win"))
        .count() as u32;
    let mem_losses = person
        .memories
        .iter()
        .filter(|m| {
            matches!(
                m.get("kind").and_then(Value::as_str),
                Some("duel_loss" | "duel_defeat")
            )
        })
        .count() as u32;
    let duel_wins = read_u32_extra(person, "duel_wins")
        .max(mem_wins)
        .max(duel_best_streak);
    let duel_losses = read_u32_extra(person, "duel_losses").max(mem_losses);
    let scars = collect_person_scars(person, lang);
    IronmanLedgerSummary {
        ironman_one_life,
        duel_win_streak,
        duel_best_streak,
        duel_wins,
        duel_losses,
        scars,
    }
}

/// Computes a diegetic realm-gap danger omen comparing `actor` vs `opponent` (`T-029`).
#[must_use]
pub(crate) fn compute_realm_gap_omen(
    actor_realm: i64,
    opponent_realm: i64,
    actor_power: Option<f64>,
    opponent_power: Option<f64>,
    ironman_lethal: bool,
    lang: Lang,
) -> RealmGapOmenDto {
    let realm_gap = opponent_realm.saturating_sub(actor_realm).clamp(-10, 10) as i32;
    let power_ratio = match (actor_power, opponent_power) {
        (Some(a), Some(b)) if a.is_finite() && b.is_finite() && a > 0.0 && b >= 0.0 => {
            Some(b / a).filter(|r| r.is_finite()).map(|r| r.max(0.0))
        }
        _ => None,
    };
    let severity = if realm_gap >= 3 || (realm_gap >= 2 && power_ratio.is_some_and(|r| r >= 8.0)) {
        "mortal_omen"
    } else if realm_gap == 2
        || (realm_gap == 1 && (ironman_lethal || power_ratio.is_some_and(|r| r >= 3.0)))
    {
        "perilous"
    } else if realm_gap == 1 || (realm_gap == 0 && power_ratio.is_some_and(|r| r >= 4.0)) {
        "caution"
    } else {
        "even"
    };
    let headline = match severity {
        "mortal_omen" => {
            if ironman_lethal {
                lang.pick(
                    "Mortal Omen: overwhelming realm chasm — One-Life defeat is final.",
                    "Hung Triệu Chí Mạng: chênh lệch đại cảnh giới — bại trận Độc Mệnh sẽ thân tử đạo tiêu.",
                    "绝命凶兆：大境界鸿沟难越——独命战败即身死道消。",
                )
            } else {
                lang.pick(
                    "Mortal Omen: overwhelming realm chasm (+2/+3 realms).",
                    "Hung Triệu Chí Mạng: đối thủ vượt nhiều đại cảnh giới.",
                    "绝命凶兆：对手境界远高于你。",
                )
            }
        }
        "perilous" => {
            if ironman_lethal {
                lang.pick(
                    "Perilous Omen: higher-realm foe threatens your One-Life seal.",
                    "Hiểm Triệu: đối thủ cao cảnh giới đe dọa ấn Độc Mệnh.",
                    "凶险征兆：高境强敌威胁你的独命之誓。",
                )
            } else {
                lang.pick(
                    "Perilous Omen: opponent stands above your realm.",
                    "Hiểm Triệu: đối thủ ở cảnh giới cao hơn.",
                    "凶险征兆：对手境界高于你。",
                )
            }
        }
        "caution" => lang.pick(
            "Caution: opponent holds a realm or power edge.",
            "Cảnh Giác: đối thủ nhỉnh hơn về cảnh giới hoặc thực lực.",
            "戒备：对手在境界或战力上占优。",
        ),
        _ => "",
    }
    .to_owned();
    RealmGapOmenDto {
        realm_gap,
        severity: severity.to_owned(),
        power_ratio,
        ironman_lethal,
        headline,
    }
}

fn collect_milestone_ids(src: Option<&Value>, out: &mut BTreeSet<String>) {
    let Some(src) = src else {
        return;
    };
    if let Some(arr) = src.as_array() {
        for v in arr {
            if let Some(id) = v.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                out.insert(id.to_owned());
            }
        }
    } else if let Some(obj) = src.as_object() {
        for (k, v) in obj {
            if v != &Value::Bool(false) && !k.trim().is_empty() {
                out.insert(k.clone());
            }
        }
    }
}

/// Account-level One-Life milestones already credited for Karma (`session.knowledge` only).
fn credited_account_one_life_milestones(session: &SessionState) -> BTreeSet<String> {
    let mut out = BTreeSet::new();
    collect_milestone_ids(session.knowledge.get(ONE_LIFE_MILESTONES_KEY), &mut out);
    out
}

/// Union of account-credited milestones and milestones unlocked earlier in the current life.
fn persisted_one_life_milestones(
    player: Option<&PersonRecord>,
    session: &SessionState,
) -> BTreeSet<String> {
    let mut out = credited_account_one_life_milestones(session);
    collect_milestone_ids(
        player.and_then(|p| p.extras.get(ONE_LIFE_MILESTONES_KEY)),
        &mut out,
    );
    out
}

fn milestone_condition_met(
    cond: &DataVal,
    player: &PersonRecord,
    session: &SessionState,
    db: &WorldDb,
) -> bool {
    let kind = cond.get("type").and_then(DataVal::as_str).unwrap_or("");
    let ledger = collect_character_ironman_ledger(player, session, db, Lang::En);
    match kind {
        "duel_wins" => {
            let need = cond
                .get("min")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1) as u32;
            ledger.duel_wins >= need
        }
        "win_streak" => {
            let need = cond
                .get("min")
                .and_then(DataVal::as_i64)
                .unwrap_or(3)
                .max(1) as u32;
            ledger.duel_best_streak >= need
        }
        "age" => {
            let need = cond.get("min").and_then(DataVal::as_f64).unwrap_or(26.0);
            player.age >= need - 1e-6
        }
        "realm" => {
            let need = cond
                .get("min_realm_index")
                .and_then(DataVal::as_i64)
                .unwrap_or(1);
            player.realm_index >= need
        }
        "scars" => {
            let need = cond
                .get("min")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1) as usize;
            ledger.scars.len() >= need
        }
        "preset_age" => {
            let min_age = cond
                .get("min_age")
                .and_then(DataVal::as_f64)
                .unwrap_or(26.0);
            if player.age < min_age - 1e-6 {
                return false;
            }
            let active = active_storyteller_preset(db);
            cond.get("presets")
                .and_then(DataVal::as_list)
                .is_some_and(|list| list.iter().filter_map(DataVal::as_str).any(|p| p == active))
        }
        _ => false,
    }
}

/// Evaluates all early One-Life Codex/Karma milestones from `meta_codex.json` (`T-029`).
#[must_use]
pub(crate) fn evaluate_one_life_milestones(
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    lang: Lang,
) -> Vec<OneLifeMilestoneDto> {
    let Some(list) = gd.and_then(|d| {
        d.meta_codex
            .config
            .get("one_life_milestones")
            .and_then(DataVal::as_list)
    }) else {
        return Vec::new();
    };
    let persisted = persisted_one_life_milestones(player, session);
    let elig = codex_achievement_eligibility_dto(player, session, db, gd);
    let can_unlock_live = elig.can_earn_one_life;

    list.iter()
        .filter_map(|m| {
            let id = m.get("id").and_then(DataVal::as_str)?.trim().to_owned();
            if id.is_empty() {
                return None;
            }
            let name = match lang {
                Lang::Vi => m.get("name_vi").or_else(|| m.get("name")),
                Lang::Zh => m.get("name_zh").or_else(|| m.get("name")),
                Lang::En => m.get("name"),
            }
            .and_then(DataVal::as_str)
            .unwrap_or(&id)
            .to_owned();
            let desc = match lang {
                Lang::Vi => m.get("desc_vi").or_else(|| m.get("desc")),
                Lang::Zh => m.get("desc_zh").or_else(|| m.get("desc")),
                Lang::En => m.get("desc"),
            }
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
            let karma_reward = m
                .get("karma_reward")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .clamp(0, 100) as i32;
            let live_ok = can_unlock_live
                && player.is_some_and(|p| {
                    m.get("condition")
                        .is_some_and(|c| milestone_condition_met(c, p, session, db))
                });
            Some(OneLifeMilestoneDto {
                unlocked: persisted.contains(&id) || live_ok,
                id,
                name,
                desc,
                karma_reward,
            })
        })
        .collect()
}

/// Computes newly earned one-time One-Life milestone Karma (`total_karma`, `newly_unlocked_ids`).
#[must_use]
pub(crate) fn compute_new_one_life_milestone_karma(
    db: &WorldDb,
    gd: Option<&GameData>,
    session: &SessionState,
    person: &PersonRecord,
) -> (i64, Vec<String>) {
    let elig = codex_achievement_eligibility_dto(Some(person), session, db, gd);
    if !elig.can_earn_one_life {
        return (0, Vec::new());
    }
    let already = credited_account_one_life_milestones(session);
    let rows = evaluate_one_life_milestones(Some(person), session, db, gd, Lang::En);
    let mut total = 0_i64;
    let mut newly = Vec::new();
    for row in rows {
        if row.unlocked && !already.contains(&row.id) {
            total += i64::from(row.karma_reward.max(0));
            newly.push(row.id);
        }
    }
    (total, newly)
}

/// Credits newly earned one-time One-Life milestone Karma into `session` and returns the delta.
pub(crate) fn credit_one_life_milestones_into_session(
    db: &WorldDb,
    gd: Option<&GameData>,
    session: &mut SessionState,
    person: &PersonRecord,
) -> i64 {
    let (ol_karma, newly_ol) = compute_new_one_life_milestone_karma(db, gd, session, person);
    if newly_ol.is_empty() {
        return 0;
    }
    let mut unlocked: Vec<String> = session
        .knowledge
        .get(ONE_LIFE_MILESTONES_KEY)
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    for mid in &newly_ol {
        if !unlocked.contains(mid) {
            unlocked.push(mid.clone());
        }
    }
    session.knowledge.insert(
        ONE_LIFE_MILESTONES_KEY.to_owned(),
        Value::Array(unlocked.into_iter().map(Value::String).collect()),
    );
    if ol_karma > 0 {
        session.karma = session.karma.saturating_add(ol_karma);
        let cur_bank = session
            .knowledge
            .get(ONE_LIFE_KARMA_BANK_KEY)
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0);
        session.knowledge.insert(
            ONE_LIFE_KARMA_BANK_KEY.to_owned(),
            serde_json::json!(cur_bank.saturating_add(ol_karma)),
        );
    }
    session.last_death.insert(
        "one_life_milestones_earned".to_owned(),
        serde_json::json!(newly_ol),
    );
    ol_karma
}
