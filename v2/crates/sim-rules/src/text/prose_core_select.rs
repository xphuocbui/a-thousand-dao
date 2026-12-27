//! Chronicle core-bank selection and family/kind normalizers
//! ported from `prose_composer.gd:2609-2972`.

use sim_core::OrdMap;
use sim_data::DataVal;

use super::prose::{ProseFilterContext, pick_clause};

const TECHNIQUE_SUFFIX_PROBES: &[&str] = &[
    "sword scripture",
    "palm canon",
    "breath sutra",
    "dao mantra",
    "soul method",
    "fist manual",
    "sabre form",
    "mind codex",
    "step art",
    "seal verse",
    "finger technique",
    "qi treatise",
    "spear classic",
    "blade scroll",
    "heart liturgy",
    "formation chart",
    "sword art",
    "palm method",
    "blade art",
    "đao thức",
    "kiếm pháp",
    "chưởng kinh",
    "chân kinh",
    "tâm pháp",
    "bí tịch",
    "quyền phổ",
    "thương pháp",
    "khẩu quyết",
    "trận đồ",
    "tâm kinh",
];

const ALREADY_RUINED_PLACE_PREFIXES: &[&str] = &[
    "ruined ",
    "ruins of ",
    "ruins in ",
    "ancient ruins of ",
    "ancient ruins in ",
    "phế ",
    "di tích ",
    "phế tích ",
    "tàn tích ",
    "di chỉ ",
];

pub(super) fn strings(val: Option<&DataVal>) -> Vec<String> {
    val.and_then(DataVal::as_list)
        .unwrap_or(&[])
        .iter()
        .filter_map(DataVal::as_str)
        .map(str::to_owned)
        .collect()
}

pub(super) fn slot_truthy(slots: &OrdMap<String, String>, key: &str) -> bool {
    slots
        .get(key)
        .is_some_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "true" | "1" | "yes"))
}

pub(super) fn normalize_schism_kind(kind_s: &str, cause_s: &str) -> &'static str {
    for raw in [kind_s, cause_s] {
        let s = raw.trim().to_ascii_lowercase();
        if s.is_empty() || s == "default" {
            continue;
        }
        if matches!(
            s.as_str(),
            "doctrine" | "doctrinal" | "ideology" | "orthodoxy"
        ) || s.contains("doctrin")
            || s.contains("ideolog")
        {
            return "doctrine";
        }
        if matches!(
            s.as_str(),
            "succession" | "leadership" | "headship" | "heir"
        ) || s.contains("success")
            || s.contains("headship")
        {
            return "succession";
        }
        if matches!(
            s.as_str(),
            "elder_revolt" | "revolt" | "coup" | "elder_coup" | "mutiny" | "faction" | "rebellion"
        ) || s.contains("revolt")
            || s.contains("coup")
            || s.contains("mutin")
        {
            return "elder_revolt";
        }
    }
    "default"
}

pub(super) fn normalize_succession_kind(
    kind_s: &str,
    outcome_s: &str,
    actor_s: &str,
) -> &'static str {
    let k = if kind_s.trim().is_empty() {
        outcome_s.trim().to_ascii_lowercase()
    } else {
        kind_s.trim().to_ascii_lowercase()
    };
    if matches!(
        k.as_str(),
        "vacant" | "sect_dissolution" | "dissolution" | "dissolved"
    ) || actor_s.trim().is_empty()
    {
        return "vacant";
    }
    if matches!(
        k.as_str(),
        "old_age" | "death" | "natural" | "natural_death"
    ) {
        return "natural";
    }
    if matches!(
        k.as_str(),
        "violent" | "duel" | "tribulation" | "slain" | "combat" | "war"
    ) {
        return "violent";
    }
    if matches!(k.as_str(), "coup" | "rebellion" | "revolt" | "usurped") {
        return "coup";
    }
    "default"
}

const REDUNDANT_RUIN_CORE_PHRASES: &[&str] = &[
    "ruin of {place}",
    "ruin at {place}",
    "ruined grounds of {place}",
    "monument of ruin",
    "newly formed ruin",
    "fresh ruin",
    "permanent battlefield ruin",
    "into a permanent",
    "into an enduring",
    "into a haunted",
    "into a perilous",
    "into a grim",
    "into a scarred",
    "into a mythic",
    "into a legendary",
    "into a resonant",
    "into a forbidding",
    "into a lasting",
    "into a stark",
    "phế tích tại {place}",
    "phế tích {place}",
    "di tích tại {place}",
    "di tích {place}",
    "chứng tích đổ nát",
    "di tích mới",
    "phế tích mới",
    "biến {place} thành",
];

fn is_redundant_ruin_core_tpl(low_tpl: &str) -> bool {
    !low_tpl.is_empty()
        && REDUNDANT_RUIN_CORE_PHRASES
            .iter()
            .any(|p| low_tpl.contains(p))
}

pub(super) fn is_already_ruined_place(place_name: &str) -> bool {
    let low = super::prose::normalize_vi_probe(place_name);
    !low.is_empty()
        && ALREADY_RUINED_PLACE_PREFIXES
            .iter()
            .any(|pref| low.starts_with(pref))
}

pub(super) fn is_technique_name(item_name: &str) -> bool {
    let low = super::prose::normalize_vi_probe(item_name);
    !low.is_empty() && TECHNIQUE_SUFFIX_PROBES.iter().any(|suf| low.contains(suf))
}

fn bank_get(bank: Option<&DataVal>, key: &str) -> Vec<String> {
    if key.is_empty() {
        return Vec::new();
    }
    strings(bank.and_then(|b| b.get(key)))
}

fn pick_non_empty(bank: Option<&DataVal>, keys: &[&str]) -> Vec<String> {
    for &k in keys {
        let p = bank_get(bank, k);
        if !p.is_empty() {
            return p;
        }
    }
    Vec::new()
}

/// Selects the event core template from `records.cores_*` across all chronicle families,
/// matching `prose_composer.gd:2609-2890` including `"tick_duel_kill"`.
///
/// When `peer_records` is supplied, redundant-ruin and `{target}` filters are applied
/// symmetrically across active + peer pools so EN and VI select identical template indices.
pub(super) fn core_from_bank_with_peer(
    records: &DataVal,
    peer_records: Option<&DataVal>,
    event_id: &str,
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Option<(String, Option<String>)> {
    let slot = |k: &str| slots.get(k).map(String::as_str).unwrap_or("");
    let pool = raw_core_pool(records, comp_id, ctx, slots);
    if pool.is_empty() {
        return None;
    }
    let peer_pool = peer_records.map(|pr| raw_core_pool(pr, comp_id, ctx, slots));
    let mut kept: Vec<usize> = (0..pool.len()).collect();
    if matches!(comp_id, "ruin_formed" | "ruin_deepened")
        && (slot_truthy(slots, "already_ruined") || is_already_ruined_place(slot("place")))
    {
        let non_red: Vec<usize> = kept
            .iter()
            .copied()
            .filter(|&i| {
                let act_red = is_redundant_ruin_core_tpl(&pool[i].to_lowercase());
                let peer_red = peer_pool
                    .as_ref()
                    .and_then(|pp| pp.get(i))
                    .is_some_and(|tpl| is_redundant_ruin_core_tpl(&tpl.to_lowercase()));
                !act_red && !peer_red
            })
            .collect();
        if !non_red.is_empty() {
            kept = non_red;
        }
    }
    if slot("target").trim().is_empty() {
        let solo: Vec<usize> = kept
            .iter()
            .copied()
            .filter(|&i| {
                let act_tgt = pool[i].contains("{target}");
                let peer_tgt = peer_pool
                    .as_ref()
                    .and_then(|pp| pp.get(i))
                    .is_some_and(|tpl| tpl.contains("{target}"));
                !act_tgt && !peer_tgt
            })
            .collect();
        if !solo.is_empty() {
            kept = solo;
        }
    }
    let filtered: Vec<String> = kept.iter().map(|&i| pool[i].clone()).collect();
    let picked = pick_clause(&filtered, event_id, comp_id, "core", ctx)?;
    let orig_idx = kept[picked.orig_idx];
    let peer_text = peer_pool
        .as_ref()
        .and_then(|pp| pp.get(orig_idx))
        .map(|s| s.trim().to_owned());
    Some((picked.text, peer_text))
}

fn raw_core_pool(
    records: &DataVal,
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Vec<String> {
    let slot = |k: &str| slots.get(k).map(String::as_str).unwrap_or("");
    match comp_id {
        "arc_stage" | "arc_climax" => {
            let bank = records.get("cores_arc_stage");
            let fam = slot("family_id");
            let stg = if comp_id == "arc_climax" {
                4
            } else {
                slot("stage").parse::<i64>().unwrap_or(1).clamp(1, 4)
            };
            let fam_key = format!("{fam}.{stg}");
            let def_key = format!("default.{stg}");
            let p = if !fam.is_empty() {
                pick_non_empty(bank, &[fam_key.as_str(), def_key.as_str()])
            } else {
                bank_get(bank, &def_key)
            };
            if p.is_empty() {
                select_arc_fallback(records, ctx, slots)
            } else {
                p
            }
        }
        "arc_fallback" => select_arc_fallback(records, ctx, slots),
        "milestone_intent" => pick_non_empty(
            records.get("cores_milestone_intent"),
            &[ctx.kind.as_str(), "default"],
        ),
        "milestone_outcome" | "milestone_complete" => select_milestone_outcome(records, ctx, slots),
        "memory_entry" => {
            let bank = records.get("cores_memory_entry");
            let raw = [slot("mem_kind"), ctx.outcome.as_str(), ctx.kind.as_str()]
                .into_iter()
                .find(|s| !s.is_empty())
                .unwrap_or("");
            let mapped = match raw {
                "duel_defeat" if bank_get(bank, "duel_defeat").is_empty() => "duel_loss",
                "dao_lu_bond" if bank_get(bank, "dao_lu_bond").is_empty() => "bond_formed",
                "spouse_died" if !bank_get(bank, "widowed").is_empty() => "widowed",
                other => other,
            };
            pick_non_empty(bank, &[mapped, "default"])
        }
        "trait_shift" | "trait_drift" => {
            let bank = records.get("cores_trait_shift");
            let key = if !slot("old_trait").is_empty() && !bank_get(bank, "with_old").is_empty() {
                "with_old"
            } else {
                "default"
            };
            bank_get(bank, key)
        }
        "coloc_duel" | "duel_win" | "duel_spar" | "duel_lethal" | "tick_duel_kill" => {
            select_duel_core(records, comp_id, ctx, slots)
        }
        "coloc_bond" | "bond_formed" => select_bond_core(records, ctx, slots),
        "coloc_betrayal" | "betrayal" => {
            let xk = if ctx.outcome.is_empty() {
                ctx.kind.as_str()
            } else {
                ctx.outcome.as_str()
            };
            pick_non_empty(
                records.get("cores_coloc_betrayal"),
                &[xk, "betrayal", "default"],
            )
        }
        "dynamic_era_shift" => {
            let ek = if slot("era_id").is_empty() {
                ctx.kind.as_str()
            } else {
                slot("era_id")
            };
            pick_non_empty(records.get("cores_dynamic_era_shift"), &[ek, "default"])
        }
        "great_power_shift" => {
            let gk = match ctx.kind.as_str() {
                "hegemon_changed" => "hegemon_change",
                "entered_top6" => "top6_enter",
                "exited_top6" => "top6_exit",
                other => other,
            };
            pick_non_empty(records.get("cores_great_power_shift"), &[gk, "default"])
        }
        "ruin_formed" | "ruin_deepened" => {
            let bank = records.get("cores_ruin_formed");
            let is_ar =
                slot_truthy(slots, "already_ruined") || is_already_ruined_place(slot("place"));
            let rfk = if is_ar && !bank_get(bank, "already_ruined").is_empty() {
                "already_ruined"
            } else if comp_id == "ruin_deepened" {
                "ruin_deepened"
            } else {
                ctx.kind.as_str()
            };
            pick_non_empty(bank, &[rfk, "default"])
        }
        "sect_schism" => {
            let bank = records.get("cores_sect_schism");
            let sck = normalize_schism_kind(&ctx.kind, slot("cause_kind"));
            let mut p = Vec::new();
            if !slot("other_sect").is_empty() {
                let sp_key = format!("{sck}_splinter");
                p = pick_non_empty(bank, &[sp_key.as_str(), "default_splinter"]);
            }
            if p.is_empty() {
                p = pick_non_empty(bank, &[sck, "default"]);
            }
            p
        }
        "sect_succession" => {
            let actor = if slot("actor").is_empty() {
                slot("actor_name")
            } else {
                slot("actor")
            };
            let suk = normalize_succession_kind(&ctx.kind, &ctx.outcome, actor);
            pick_non_empty(records.get("cores_sect_succession"), &[suk, "default"])
        }
        "tie_end" => {
            let bank = records.get("cores_tie_end");
            let raw_tk = slot("tie_kind").trim();
            let te_rsn = slot("reason").trim().to_ascii_lowercase();
            let te_oc = ctx.outcome.trim().to_ascii_lowercase();
            let tek = if (te_rsn == "divorced" || te_oc == "divorced")
                && !bank_get(bank, "divorced").is_empty()
            {
                "divorced"
            } else {
                match raw_tk {
                    "sworn" | "sworn_bond" | "brother" | "sibling" => "ket_nghia",
                    "master_disciple" | "mentor" | "disciple" | "teacher" => "su_do",
                    "spouse" | "dao_companion" | "marriage" | "dao_lu_bond" => "dao_lu",
                    "friendship" | "ally" => "friend",
                    other => other,
                }
            };
            pick_non_empty(bank, &[tek, "default"])
        }
        "war_declared" | "ht_fallen" | "lineage_founded" | "sect_shattered" => {
            let key = format!("cores_{comp_id}");
            pick_non_empty(
                records.get(&key),
                &[ctx.kind.as_str(), "default", "generic"],
            )
        }
        _ => {
            let key = format!("cores_{comp_id}");
            if let Some(cores) = records.get(&key) {
                if cores.as_list().is_some() {
                    strings(Some(cores))
                } else {
                    let outcome_key = if matches!(ctx.outcome.as_str(), "default" | "generic") {
                        ""
                    } else {
                        ctx.outcome.as_str()
                    };
                    pick_non_empty(
                        Some(cores),
                        &[outcome_key, ctx.kind.as_str(), "default", "generic"],
                    )
                }
            } else {
                bank_get(records.get("cores_arc_fallback"), "default")
            }
        }
    }
}

fn select_arc_fallback(
    records: &DataVal,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Vec<String> {
    let bank = records.get("cores_arc_fallback");
    let raw = [
        ctx.outcome.as_str(),
        slots.get("reason").map(String::as_str).unwrap_or(""),
        ctx.kind.as_str(),
    ]
    .into_iter()
    .find(|s| !s.is_empty())
    .unwrap_or("");
    let rk = match raw {
        "actor_possessed" => "possessed",
        "player_courting" => "courting",
        other => other,
    };
    pick_non_empty(bank, &[rk, "closure", "default"])
}

fn select_duel_core(
    records: &DataVal,
    comp_id: &str,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Vec<String> {
    let bank = records.get("cores_coloc_duel");
    let oc = if !ctx.outcome.is_empty() {
        ctx.outcome.as_str()
    } else {
        match comp_id {
            "duel_lethal" | "tick_duel_kill" => "lethal",
            "duel_spar" => "spar",
            "duel_win" => "victory",
            _ => "",
        }
    };
    let is_lethal = oc == "lethal"
        || slot_truthy(slots, "lethal")
        || matches!(comp_id, "duel_lethal" | "tick_duel_kill");
    if is_lethal && !bank_get(bank, "lethal").is_empty() {
        return bank_get(bank, "lethal");
    }
    if (oc == "upset" || slot_truthy(slots, "upset")) && !bank_get(bank, "upset").is_empty() {
        return bank_get(bank, "upset");
    }
    if matches!(oc, "spar" | "victory") && !bank_get(bank, oc).is_empty() {
        return bank_get(bank, oc);
    }
    if matches!(oc, "nonlethal" | "spar") && !bank_get(bank, "nonlethal").is_empty() {
        return bank_get(bank, "nonlethal");
    }
    pick_non_empty(bank, &[oc, ctx.kind.as_str(), "victory", "default"])
}

fn select_bond_core(
    records: &DataVal,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Vec<String> {
    let bank = records.get("cores_coloc_bond");
    let raw = [
        ctx.outcome.as_str(),
        slots.get("tie_kind").map(String::as_str).unwrap_or(""),
        ctx.kind.as_str(),
    ]
    .into_iter()
    .find(|s| !s.is_empty())
    .unwrap_or("");
    let bk = match raw {
        "ket_nghia" => "sworn",
        "su_do" => "master_disciple",
        "friendship" => "friend",
        "reconciliation" => "reconcile",
        other => other,
    };
    if slot_truthy(slots, "renewed_bond")
        && matches!(bk, "" | "friend")
        && !bank_get(bank, "renewed_bond").is_empty()
    {
        return bank_get(bank, "renewed_bond");
    }
    pick_non_empty(bank, &[bk, "friend", "default"])
}

fn select_milestone_outcome(
    records: &DataVal,
    ctx: &ProseFilterContext,
    slots: &OrdMap<String, String>,
) -> Vec<String> {
    let bank = records.get("cores_milestone_outcome");
    let mk = ctx.kind.as_str();
    let oc = match ctx.outcome.as_str() {
        "usurped" => "usurped_elder",
        "enlightened" => "seclusion_insight",
        "pilgrimage_insight" => "ruin_pilgrimage",
        "alchemy_setback" => "cauldron_ruined",
        other => other,
    };
    let npk = slots
        .get("name_part_kind")
        .map(String::as_str)
        .unwrap_or("");
    let item = slots.get("item").map(String::as_str).unwrap_or("");
    let oc = if oc == "forged_relic" && (npk == "art" || is_technique_name(item)) {
        "forged_art"
    } else {
        oc
    };
    if !oc.is_empty() {
        let p = bank_get(bank, oc);
        if !p.is_empty() {
            return p;
        }
    }
    if matches!(oc, "setback" | "fail" | "failed" | "loss") {
        let mapped = match mk {
            "usurp_elder_seat" => "repelled",
            "claim_sect_elder_seat" => "elder_claim_repelled",
            "avenge_fallen_kin" => "avenge_failed",
            "alchemy_grand_concoction" => "cauldron_ruined",
            "pilgrimage_holy_peak" => "pilgrimage_repelled",
            "seclusion_trial" => "scarred",
            "take_protege" => "sought_protege",
            _ => "",
        };
        let dotted = format!("{mk}.setback");
        return pick_non_empty(bank, &[mapped, dotted.as_str(), "repelled", "default"]);
    }
    if mk == "forge_signature_art_or_relic" {
        let npk = slots
            .get("name_part_kind")
            .map(String::as_str)
            .unwrap_or("");
        let item = slots.get("item").map(String::as_str).unwrap_or("");
        let fkey = if npk == "art" || is_technique_name(item) || npk != "relic" {
            "forged_art"
        } else {
            "forged_relic"
        };
        return pick_non_empty(bank, &[fkey, "default"]);
    }
    let success_key = match mk {
        "take_protege" => "took_protege",
        "usurp_elder_seat" => "usurped_elder",
        "claim_sect_elder_seat" => "claimed_elder_seat",
        "avenge_fallen_kin" => "avenged_kin",
        "alchemy_grand_concoction" => "grand_concoction",
        "pilgrimage_holy_peak" => "holy_pilgrimage",
        "found_branch_clan" => "founded_clan",
        "seclusion_trial" => "seclusion_insight",
        other => other,
    };
    pick_non_empty(bank, &[success_key, mk, "default"])
}
