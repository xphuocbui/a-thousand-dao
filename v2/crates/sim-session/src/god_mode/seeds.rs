//! All 10 curated multi-step narrative Story Seeds for sandbox God Mode.

use sim_api::StorySeedDto;
use sim_core::{PersonId, PlaceId, SectId};

use crate::SimHost;

use super::{GodModeArgs, GodOpOutcome, dispatch_god_op_unchecked, place_key};

/// Returns metadata descriptors for all 10 curated narrative story seeds (English).
#[must_use]
pub fn story_seed_catalog() -> Vec<StorySeedDto> {
    story_seed_catalog_localized("en")
}

/// Returns locale-aware metadata descriptors for all 10 curated narrative story seeds (`en`, `vi`, `zh_CN`).
#[must_use]
pub fn story_seed_catalog_localized(locale: &str) -> Vec<StorySeedDto> {
    type SeedRow = (
        &'static str,
        &'static str,
        &'static str,
        &'static str,
        &'static str,
        &'static str,
        &'static str,
        bool,
    );
    const SEEDS: &[SeedRow] = &[
        (
            "anoint_underdog",
            "Anoint Underdog",
            "Empower a struggling cultivator into a rising protagonist.",
            "Sắc Phong Hàn Sĩ",
            "Nâng đỡ một tán tu khốn khó thành thiên kiêu quật khởi.",
            "敕封寒士",
            "扶持一位困顿修士崛起为天骄。",
            true,
        ),
        (
            "spark_great_war",
            "Spark Great War",
            "Ignite conflict between two major sects.",
            "Khơi Mào Đại Chiến",
            "Châm ngòi chiến hỏa giữa hai đại tông môn.",
            "点燃大战",
            "挑起两大宗门间的烽火。",
            false,
        ),
        (
            "awaken_rival_prodigies",
            "Awaken Rival Prodigies",
            "Spawn competing geniuses across the continent.",
            "Thiên Kiêu Tranh Phong",
            "Giáng sinh các thiên tài cạnh tranh khắp đại lục.",
            "天骄争锋",
            "令竞争天骄现世于大陆。",
            false,
        ),
        (
            "ancient_relic_awakening",
            "Ancient Relic Awakening",
            "Reveal a legendary relic tempting local powers.",
            "Cổ Bảo Xuất Thế",
            "Hé lộ dị bảo thượng cổ khiến quần hùng tranh đoạt.",
            "古宝出世",
            "显现上古遗宝，引动各方争夺。",
            false,
        ),
        (
            "heavenly_tribulation_storm",
            "Tribulation Storm",
            "Accelerate breakthrough crises across top realms.",
            "Thiên Kiếp Bão Táp",
            "Đẩy nhanh kiếp nạn đột phá nơi các cao thủ cảnh giới cao.",
            "天劫风暴",
            "在高境修士间引发连续天劫危机。",
            false,
        ),
        (
            "spark_coalition",
            "Spark Coalition",
            "Form a defensive pact among pressured sects.",
            "Liên Minh Phòng Thủ",
            "Lập minh ước phòng vệ giữa các tông môn chịu áp lực.",
            "缔结同盟",
            "促成受压宗门结成守望同盟。",
            false,
        ),
        (
            "rise_of_new_dynasty",
            "Rise of New Dynasty",
            "Catalyze a minor sect into an ascending power.",
            "Tân Triều Quật Khởi",
            "Thúc đẩy tiểu tông môn trỗi dậy thành thế lực mới.",
            "新朝崛起",
            "催化小宗门跃升为新兴势力。",
            false,
        ),
        (
            "shatter_the_hegemon",
            "Shatter the Hegemon",
            "Fracture the leading sect with internal strife.",
            "Phá Vỡ Bá Chủ",
            "Làm tan rã đại tông đứng đầu bởi biến cố nội bộ.",
            "瓦解霸主",
            "以内乱与天威动摇顶尖宗门。",
            false,
        ),
        (
            "relic_bloodbath",
            "Relic Bloodbath",
            "Trigger high-stakes contention around a treasure site.",
            "Huyết Chiến Đoạt Bảo",
            "Khơi dậy tranh đoạt đẫm máu quanh dị bảo xuất thế.",
            "血战夺宝",
            "围绕宝地触发生死角逐。",
            false,
        ),
        (
            "age_of_cataclysm",
            "Age of Cataclysm",
            "Shift the continent into a turbulent era.",
            "Thời Đại Đại Kiếp",
            "Đẩy toàn đại lục bước vào kỷ nguyên loạn thế.",
            "大劫时代",
            "将整片大陆推入动荡纪元。",
            false,
        ),
    ];
    let lc = locale.trim().to_ascii_lowercase();
    let is_vi = lc.starts_with("vi");
    let is_zh = lc.starts_with("zh");
    SEEDS
        .iter()
        .map(
            |&(seed_id, t_en, s_en, t_vi, s_vi, t_zh, s_zh, requires_target)| {
                let (title, summary) = if is_vi {
                    (t_vi, s_vi)
                } else if is_zh {
                    (t_zh, s_zh)
                } else {
                    (t_en, s_en)
                };
                StorySeedDto {
                    seed_id: seed_id.to_owned(),
                    title: title.to_owned(),
                    summary: summary.to_owned(),
                    requires_target,
                }
            },
        )
        .collect()
}

/// Executes one curated multi-step Story Seed without capturing duplicate checkpoints
/// (caller `handle_run_story_seed_full` owns the single atomic rollback point).
pub(super) fn execute_story_seed(
    host: &mut SimHost,
    seed_id: &str,
    target_id: Option<&str>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    let npcs = pick_living_npcs(host, 4);
    let sects = pick_active_sects(host, 3);
    let places = pick_places(host, 3);
    let primary_npc = target_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| npcs.first().map(ToString::to_string))
        .ok_or((
            "no_living_npc",
            "No living cultivator available.".to_owned(),
        ))?;
    let secondary_npc = npcs
        .iter()
        .find(|p| p.to_string() != primary_npc)
        .map(ToString::to_string)
        .unwrap_or_else(|| primary_npc.clone());
    let sect_a = sects
        .first()
        .map(ToString::to_string)
        .ok_or(("no_active_sect", "No active sect available.".to_owned()))?;
    let sect_b = sects
        .get(1)
        .map(ToString::to_string)
        .unwrap_or_else(|| sect_a.clone());
    let sect_c = sects
        .get(2)
        .map(ToString::to_string)
        .unwrap_or_else(|| sect_b.clone());
    let place_a = places
        .first()
        .map(|&l| place_key(l))
        .ok_or(("no_place", "No place available.".to_owned()))?;
    let place_b = places
        .get(1)
        .map(|&l| place_key(l))
        .unwrap_or_else(|| place_a.clone());

    let run = |h: &mut SimHost,
               op: &str,
               t: Option<&str>,
               s: Option<&str>,
               a: Option<f64>,
               txt: Option<&str>,
               fl: Option<bool>| {
        dispatch_god_op_unchecked(
            h,
            &GodModeArgs {
                op,
                target_id: t,
                secondary_id: s,
                amount: a,
                text: txt,
                flag: fl,
                params: None,
            },
        )
    };

    let steps = match seed_id {
        "anoint_underdog" => {
            run(
                host,
                "grant_stones",
                Some(&primary_npc),
                None,
                Some(50_000.0),
                None,
                None,
            )?;
            run(
                host,
                "advance_realm",
                Some(&primary_npc),
                None,
                None,
                None,
                None,
            )?;
            let auto_tech = host.game_data.as_deref().and_then(|gd| {
                let target_pid = primary_npc.parse::<PersonId>().ok();
                let target_realm = target_pid
                    .and_then(|id| host.db.people.get(id))
                    .map_or(1, |p| p.realm_index.max(0));
                let owned = target_pid
                    .and_then(|id| host.db.people.get(id))
                    .map(|p| &p.techniques);
                gd.items_cong_phap
                    .templates
                    .iter()
                    .find(|(_, k, t)| {
                        t.tech_kind == "main"
                            && i64::from(t.tier) <= target_realm
                            && owned.is_none_or(|m| !m.contains_key(*k))
                    })
                    .or_else(|| {
                        gd.items_cong_phap
                            .templates
                            .iter()
                            .find(|(_, k, _)| owned.is_none_or(|m| !m.contains_key(*k)))
                    })
                    .map(|(_, k, _)| (*k).to_owned())
            });
            if let Some(tid) = auto_tech {
                run(
                    host,
                    "grant_technique",
                    Some(&primary_npc),
                    None,
                    None,
                    Some(&tid),
                    None,
                )?;
            } else {
                run(
                    host,
                    "bless_bloodline",
                    Some(&primary_npc),
                    None,
                    None,
                    Some("Rising Star"),
                    None,
                )?;
            }
            3
        }
        "spark_great_war" => {
            let mut count = 0usize;
            if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
                count += 1;
            }
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_a),
                None,
                Some(1_500.0),
                None,
                None,
            )?;
            count += 1;
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_b),
                None,
                Some(1_500.0),
                None,
                None,
            )?;
            count += 1;
            count
        }
        "awaken_rival_prodigies" => {
            let before: std::collections::BTreeSet<u32> =
                host.db.living().iter().map(|id| id.as_u32()).collect();
            run(
                host,
                "create_cultivator",
                Some(&place_a),
                None,
                Some(1.0),
                Some("Azure Prodigy"),
                None,
            )?;
            run(
                host,
                "create_cultivator",
                Some(&place_b),
                None,
                Some(1.0),
                Some("Crimson Prodigy"),
                None,
            )?;
            let spawned: Vec<String> = host
                .db
                .living()
                .iter()
                .copied()
                .filter(|id| !before.contains(&id.as_u32()))
                .map(|id| id.to_string())
                .collect();
            let mut count = 2usize;
            if let [a, b] = spawned.as_slice() {
                run(
                    host,
                    "edit_tie",
                    Some(a),
                    Some(b),
                    None,
                    Some("rival"),
                    None,
                )?;
                count += 1;
            }
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("prodigy_wave"),
                None,
            )?;
            count + 1
        }
        "ancient_relic_awakening" => {
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(4.0),
                Some("Primordial Seal"),
                None,
            )?;
            run(
                host,
                "shift_land_qi",
                Some(&place_a),
                None,
                Some(1.6),
                None,
                Some(false),
            )?;
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("secret_realm"),
                None,
            )?;
            3
        }
        "heavenly_tribulation_storm" => {
            let player_id = host.db.ledger.player_id();
            let gd_opt = host.game_data.as_deref();
            let eligible_trib = |p: &sim_data::PersonRecord| {
                p.alive
                    && !p.is_beast
                    && !p.is_player
                    && gd_opt.is_some_and(|gd| {
                        sim_combat::tribulation_rules::step_for_realm(gd, p.realm_index.max(0))
                            .is_some()
                    })
            };
            let mut trib_candidates: Vec<PersonId> = host
                .db
                .living()
                .iter()
                .copied()
                .filter(|&pid| {
                    Some(pid) != player_id && host.db.people.get(pid).is_some_and(eligible_trib)
                })
                .collect();
            trib_candidates.sort_by(|a, b| a.cmp_numeric(*b));
            let mut picked: Vec<String> = Vec::with_capacity(2);
            if let Ok(req_pid) = primary_npc.parse::<PersonId>()
                && Some(req_pid) != player_id
                && host.db.people.get(req_pid).is_some_and(eligible_trib)
            {
                picked.push(primary_npc.clone());
            }
            for pid in trib_candidates {
                if picked.len() >= 2 {
                    break;
                }
                let s = pid.to_string();
                if !picked.contains(&s) {
                    picked.push(s);
                }
            }
            if picked.is_empty() {
                return Err((
                    "no_tribulation_candidate",
                    "No living cultivator at a tribulation realm for tribulation storm.".to_owned(),
                ));
            }
            for target in &picked {
                run(
                    host,
                    "trigger_tribulation",
                    Some(target),
                    None,
                    None,
                    None,
                    None,
                )?;
            }
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("demonic_incursion"),
                None,
            )?;
            picked.len() + 1
        }
        "spark_coalition" => {
            let mut count = 0usize;
            if sect_b != sect_c {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_b),
                    Some(&sect_c),
                    None,
                    Some("set_relation:pact"),
                    None,
                )?;
                count += 1;
            } else if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:pact"),
                    None,
                )?;
                count += 1;
            }
            if sect_b != sect_a {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_b),
                    Some(&sect_a),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
                count += 1;
            }
            if sect_c != sect_a && sect_c != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_c),
                    Some(&sect_a),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
                count += 1;
            }
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_b),
                None,
                Some(100_000.0),
                None,
                None,
            )?;
            count += 1;
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_c),
                None,
                Some(100_000.0),
                None,
                None,
            )?;
            count += 1;
            count
        }
        "rise_of_new_dynasty" => {
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_a),
                None,
                Some(5_000.0),
                None,
                None,
            )?;
            run(
                host,
                "shift_land_qi",
                Some(&place_a),
                None,
                Some(1.5),
                None,
                Some(false),
            )?;
            run(
                host,
                "bless_bloodline",
                Some(&primary_npc),
                None,
                None,
                Some("Imperial Dynasty"),
                None,
            )?;
            3
        }
        "shatter_the_hegemon" => {
            run(host, "shatter_sect", Some(&sect_a), None, None, None, None)?;
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(4.0),
                Some("Fallen Banner Relic"),
                None,
            )?;
            run(
                host,
                "relocate_npc",
                Some(&primary_npc),
                Some(&place_a),
                None,
                None,
                None,
            )?;
            3
        }
        "relic_bloodbath" => {
            let mut count = 2usize;
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(5.0),
                Some("Bloodjade Crown"),
                None,
            )?;
            run(
                host,
                "relocate_npc",
                Some(&primary_npc),
                Some(&place_a),
                None,
                None,
                None,
            )?;
            if secondary_npc != primary_npc {
                run(
                    host,
                    "relocate_npc",
                    Some(&secondary_npc),
                    Some(&place_a),
                    None,
                    None,
                    None,
                )?;
                run(
                    host,
                    "force_duel",
                    Some(&primary_npc),
                    Some(&secondary_npc),
                    None,
                    None,
                    None,
                )?;
                count += 2;
            }
            count
        }
        "age_of_cataclysm" => {
            let mut count = 0usize;
            run(
                host,
                "set_storyteller_rules",
                None,
                None,
                None,
                Some("turbulent_jianghu"),
                None,
            )?;
            count += 1;
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("beast_tide"),
                None,
            )?;
            count += 1;
            if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
                count += 1;
            }
            count
        }
        other => {
            return Err((
                "unknown_story_seed",
                format!("Unknown story seed '{other}'."),
            ));
        }
    };
    let title = super::display::seed_title(seed_id, &host.settings.locale);
    if steps == 0 {
        Ok(GodOpOutcome::NoOp(format!(
            "Story seed '{title}' had no eligible targets (no change)."
        )))
    } else {
        Ok(GodOpOutcome::Applied(format!(
            "Story seed '{title}' unfolded ({steps} decrees)."
        )))
    }
}

fn pick_living_npcs(host: &SimHost, limit: usize) -> Vec<PersonId> {
    let player_id = host.db.ledger.player_id();
    host.db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            Some(pid) != player_id
                && host
                    .db
                    .people
                    .get(pid)
                    .is_some_and(|p| !p.is_beast && !p.is_player)
        })
        .take(limit)
        .collect()
}

fn pick_active_sects(host: &SimHost, limit: usize) -> Vec<SectId> {
    // Rank active sects by strength proxy (great bonus + realm-weighted roster) descending (`RC05-P3-08`).
    let mut ranked: Vec<(i64, SectId)> = host
        .db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(sid, s)| {
            let great_bonus = if s.kind.as_deref() == Some("great") {
                10_000_i64
            } else {
                0
            };
            let member_score: i64 = host
                .db
                .by_sect(sid)
                .iter()
                .filter_map(|&pid| {
                    let p = host.db.people.get(pid)?;
                    (p.alive && !p.is_beast).then_some(match p.realm_index {
                        4 => 3_000,
                        3 => 400,
                        2 => 60,
                        1 => 8,
                        _ => 1,
                    })
                })
                .sum();
            (great_bonus + member_score, sid)
        })
        .collect();
    ranked.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    ranked.into_iter().take(limit).map(|(_, sid)| sid).collect()
}

fn pick_places(host: &SimHost, limit: usize) -> Vec<PlaceId> {
    host.db
        .places
        .iter()
        .map(|(lid, _)| lid)
        .take(limit)
        .collect()
}
