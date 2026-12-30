//! Pure read-only 24-fight realm reference combat benchmark (`GameQuery.benchmark_vs_reference`).
//!
//! Compiles the target fighter with `exclude_consumables = true` (`for_ranking = true`), executes
//! deterministic keyed fights against realm-matched `"typical"` and `"top_end"` reference builds,
//! computes Wilson 95% score confidence intervals, and caches results in a process-local bounded
//! cache without ever mutating `SimHost`, `WorldDb`, `host.rng`, or `sim_hash`.

use std::collections::{BTreeMap, VecDeque};
use std::sync::{Arc, Mutex, OnceLock};

use serde_json::Value;
use sim_api::{BenchmarkBucketDto, BenchmarkLadderStepDto, CombatBenchmarkView};
use sim_combat::compiler::compile_sim_build_json;
use sim_combat::engine::Fight;
use sim_combat::ranking::fnv1a_32_update;
use sim_combat::types::{Constants, FightOptions, Profile};
use sim_core::gmath;
use sim_data::{GameData, PersonRecord};

use crate::SimHost;
use crate::views::fight::fight_compile::{
    FightCompileContext, compile_person_profile_with_ctx, get_or_compile_combat_env_arc,
    person_to_sim_build_full_with_ctx,
};
use crate::views::{realm_display_name, resolve_clock_abs_season, resolve_person_id};

const FNV1A_32_OFFSET: u32 = 2_166_136_261;
const MAX_CACHE_ENTRIES: usize = 64;

#[derive(Default)]
struct BenchmarkCache {
    entries: BTreeMap<(u64, String), CombatBenchmarkView>,
    order: VecDeque<(u64, String)>,
}

static BENCHMARK_CACHE: OnceLock<Mutex<BenchmarkCache>> = OnceLock::new();

fn benchmark_cache() -> &'static Mutex<BenchmarkCache> {
    BENCHMARK_CACHE.get_or_init(|| Mutex::new(BenchmarkCache::default()))
}

/// Drops cached combat benchmark entries belonging to `host_uid`.
pub fn clear_benchmark_cache_for_host(host_uid: u64) {
    if let Ok(mut guard) = benchmark_cache().lock() {
        guard.entries.retain(|(uid, _), _| *uid != host_uid);
        guard.order.retain(|(uid, _)| *uid != host_uid);
    }
}

fn cache_get(host_uid: u64, key: &str) -> Option<CombatBenchmarkView> {
    let guard = benchmark_cache().lock().ok()?;
    let mut hit = guard.entries.get(&(host_uid, key.to_owned()))?.clone();
    hit.cached = true;
    Some(hit)
}

fn cache_put(host_uid: u64, key: String, view: CombatBenchmarkView) {
    let Ok(mut guard) = benchmark_cache().lock() else {
        return;
    };
    let full_key = (host_uid, key);
    if !guard.entries.contains_key(&full_key) {
        while guard.entries.len() >= MAX_CACHE_ENTRIES {
            if let Some(oldest) = guard.order.pop_front() {
                guard.entries.remove(&oldest);
            } else {
                break;
            }
        }
        guard.order.push_back(full_key.clone());
    }
    guard.entries.insert(full_key, view);
}

fn round_01(v: f64) -> f64 {
    if !v.is_finite() {
        return 0.0;
    }
    let r = (v * 10.0).round() / 10.0;
    if r == 0.0 { 0.0 } else { r }
}

fn finite_nonneg(v: f64) -> f64 {
    if v.is_finite() && v > 0.0 { v } else { 0.0 }
}

fn hash_json_canonical(h: &mut u32, val: &Value) {
    match val {
        Value::Null => fnv1a_32_update(h, b"null"),
        Value::Bool(b) => fnv1a_32_update(h, if *b { b"true" } else { b"false" }),
        Value::Number(n) => fnv1a_32_update(h, n.to_string().as_bytes()),
        Value::String(s) => {
            fnv1a_32_update(h, b"\"");
            fnv1a_32_update(h, s.as_bytes());
            fnv1a_32_update(h, b"\"");
        }
        Value::Array(arr) => {
            fnv1a_32_update(h, b"[");
            for (idx, item) in arr.iter().enumerate() {
                if idx > 0 {
                    fnv1a_32_update(h, b",");
                }
                hash_json_canonical(h, item);
            }
            fnv1a_32_update(h, b"]");
        }
        Value::Object(map) => {
            let sorted: BTreeMap<&str, &Value> = map.iter().map(|(k, v)| (k.as_str(), v)).collect();
            fnv1a_32_update(h, b"{");
            for (idx, (k, v)) in sorted.iter().enumerate() {
                if idx > 0 {
                    fnv1a_32_update(h, b",");
                }
                fnv1a_32_update(h, k.as_bytes());
                fnv1a_32_update(h, b":");
                hash_json_canonical(h, v);
            }
            fnv1a_32_update(h, b"}");
        }
    }
}

fn compute_build_hash(person: &PersonRecord, realm: usize, build_json: &Value) -> String {
    let mut h = FNV1A_32_OFFSET;
    let tp_lv = person
        .skills
        .as_ref()
        .and_then(|s| s.get("tran_phap"))
        .map_or(0, |sk| sk.level);
    fnv1a_32_update(
        &mut h,
        format!("{realm}|{}|{tp_lv}|", person.stage).as_bytes(),
    );
    hash_json_canonical(&mut h, build_json);
    if let Some(preset) = person
        .diagram_preset_foreseen
        .as_ref()
        .or(person.diagram.as_ref())
        && let Ok(v) = serde_json::to_value(preset)
    {
        fnv1a_32_update(&mut h, b"|");
        hash_json_canonical(&mut h, &v);
    }
    if let Some(flags) = person.interaction_flags.as_ref() {
        fnv1a_32_update(&mut h, b"|");
        hash_json_canonical(&mut h, flags);
    }
    format!("{h:08x}")
}

fn compile_reference_profile(
    gd: &GameData,
    k: &Constants,
    bucket: &str,
    realm: usize,
) -> Option<Profile> {
    let list = gd.combat_reference_fighters.fighters.get(bucket)?;
    let entry = list.get(realm)?;
    compile_sim_build_json(k, &sim_world::economy::data_val_to_json(entry)).ok()
}

fn empty_failed_bucket() -> BenchmarkBucketDto {
    BenchmarkBucketDto {
        ok: false,
        samples: 0,
        wins: 0,
        draws: 0,
        losses: 0,
        flights: 0,
        win_pct: 0.0,
        draw_pct: 0.0,
        score_pct: 0.0,
        ci_half: 0.0,
        median_s: 0.0,
        oom_pct: 0.0,
        avg_duration_s: None,
        avg_hp_left_pct: None,
        avg_dps: None,
        death_refusal_triggers: None,
    }
}

fn wilson_ci_half_pct(wins: u32, draws: u32, samples: u32) -> (f64, f64) {
    if samples == 0 {
        return (0.0, 0.0);
    }
    const Z: f64 = 1.96;
    let n = f64::from(samples);
    let score_p = (f64::from(wins) + 0.5 * f64::from(draws)) / n;
    let z2 = Z * Z;
    let denom = 1.0 + z2 / n;
    let rad = ((score_p * (1.0 - score_p) + z2 / (4.0 * n)) / n).max(0.0);
    (
        round_01(score_p * 100.0),
        round_01(((Z * gmath::sqrt(rad)) / denom) * 100.0),
    )
}

fn run_bucket(
    k: &Arc<Constants>,
    prof_a: &Arc<Profile>,
    prof_b: &Arc<Profile>,
    seed_prefix: &str,
    samples: u32,
) -> BenchmarkBucketDto {
    if samples == 0 {
        return empty_failed_bucket();
    }
    let mut fight = Box::new(Fight::new_arc(Arc::clone(k)));
    let opt = FightOptions {
        log_enabled: false,
        ..FightOptions::default()
    };
    let (mut wins, mut draws, mut losses, mut flights, mut oom_cnt, mut refusals) =
        (0_u32, 0_u32, 0_u32, 0_u32, 0_u32, 0_u32);
    let (mut total_dur_s, mut total_dealt, mut win_hp_pct_sum) = (0.0_f64, 0.0, 0.0);
    let mut secs = Vec::with_capacity(samples as usize);

    for i in 0..samples {
        let mut h = FNV1A_32_OFFSET;
        fnv1a_32_update(&mut h, format!("{seed_prefix}:{i}").as_bytes());
        fight.init_arc(Arc::clone(prof_a), Arc::clone(prof_b), u64::from(h), &opt);
        let init_ref = fight.side(0).refusals_left;
        let res = fight.run();
        refusals = refusals
            .saturating_add(init_ref.saturating_sub(fight.side(0).refusals_left).max(0) as u32);

        let dur_s = (res.t_ms.max(0) as f64) / 1000.0;
        secs.push(dur_s);
        total_dur_s += dur_s;
        total_dealt += finite_nonneg(res.a_end.dealt);
        if res.a_end.dry_at_ms >= 0
            || (res.a_end.qi_base > 0.0 && (res.a_end.qi / res.a_end.qi_base) < 0.05)
        {
            oom_cnt += 1;
        }
        let hp_pct = || {
            if res.a_end.hp_max > 0.0 {
                (res.a_end.hp / res.a_end.hp_max).clamp(0.0, 1.0) * 100.0
            } else {
                0.0
            }
        };
        if res.ending == 0 && res.winner == 0 {
            wins += 1;
            win_hp_pct_sum += hp_pct();
        } else if res.ending == 0 && res.winner == 1 {
            losses += 1;
        } else if res.ending == 2 {
            flights += 1;
            if res.fled_side == 2 {
                wins += 1;
                win_hp_pct_sum += hp_pct();
            } else if res.fled_side == 1 {
                losses += 1;
            } else {
                draws += 1;
            }
        } else {
            draws += 1;
        }
    }

    secs.sort_by(f64::total_cmp);
    let n = secs.len();
    let mid = n / 2;
    let med_s = if n % 2 == 1 {
        secs[mid]
    } else {
        (secs[mid - 1] + secs[mid]) * 0.5
    };
    let n_f = n as f64;
    let (score_pct, ci_half) = wilson_ci_half_pct(wins, draws, n as u32);
    BenchmarkBucketDto {
        ok: true,
        samples: n as u32,
        wins,
        draws,
        losses,
        flights,
        win_pct: round_01((f64::from(wins) / n_f) * 100.0),
        draw_pct: round_01((f64::from(draws) / n_f) * 100.0),
        score_pct,
        ci_half,
        median_s: round_01(med_s),
        oom_pct: round_01((f64::from(oom_cnt) / n_f) * 100.0),
        avg_duration_s: Some(round_01(total_dur_s / n_f)),
        avg_hp_left_pct: Some(if wins > 0 {
            round_01(win_hp_pct_sum / f64::from(wins))
        } else {
            0.0
        }),
        avg_dps: Some(if total_dur_s > 1e-6 {
            round_01(total_dealt / total_dur_s)
        } else {
            0.0
        }),
        death_refusal_triggers: Some(refusals),
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum BenchmarkTierMode {
    Peer,
    PlusOne,
    Ladder,
}

impl BenchmarkTierMode {
    fn parse(raw: Option<&str>) -> Result<Self, String> {
        let Some(s) = raw.map(str::trim).filter(|s| !s.is_empty()) else {
            return Ok(Self::Peer);
        };
        match s.to_ascii_lowercase().as_str() {
            "peer" => Ok(Self::Peer),
            "plus_one" | "plus1" | "+1" => Ok(Self::PlusOne),
            "ladder" | "fixed_ladder" => Ok(Self::Ladder),
            _ => Err(s.to_owned()),
        }
    }

    fn as_str(self) -> &'static str {
        match self {
            Self::Peer => "peer",
            Self::PlusOne => "plus_one",
            Self::Ladder => "ladder",
        }
    }
}

fn failed_view(
    reason: &str,
    samples: u32,
    realm_index: i32,
    tier_mode: Option<&str>,
) -> CombatBenchmarkView {
    CombatBenchmarkView {
        ok: false,
        cached: false,
        exclude_consumables: true,
        realm_index,
        season: 0,
        samples,
        build_hash: String::new(),
        reason: Some(reason.to_owned()),
        typical: None,
        top_end: None,
        tier_mode: tier_mode.map(str::to_owned),
        target_realm_index: None,
        ladder_steps: None,
    }
}

/// Runs or retrieves from bounded cache a deterministic combat benchmark against realm-matched
/// `"typical"` and `"top_end"` reference fighters (`exclude_consumables = true`, `"peer"` tier).
#[must_use]
pub fn run_combat_benchmark(
    host: &SimHost,
    person_id: Option<&str>,
    samples: Option<u32>,
) -> CombatBenchmarkView {
    run_combat_benchmark_with_mode(host, person_id, samples, None)
}

/// Runs or retrieves from bounded cache a deterministic combat benchmark supporting `"peer"`,
/// `"plus_one"` (+1 Realm), and `"ladder"` (Fixed 5-Realm Ladder) tier modes (`T-039`).
#[must_use]
pub fn run_combat_benchmark_with_mode(
    host: &SimHost,
    person_id: Option<&str>,
    samples: Option<u32>,
    tier_mode: Option<&str>,
) -> CombatBenchmarkView {
    let mode = match BenchmarkTierMode::parse(tier_mode) {
        Ok(m) => m,
        Err(bad) => {
            return failed_view(
                "invalid_tier_mode",
                samples.unwrap_or(24).clamp(1, 64),
                0,
                Some(&bad),
            );
        }
    };
    let default_samples = if mode == BenchmarkTierMode::Ladder {
        12
    } else {
        24
    };
    let eff_samples = samples.unwrap_or(default_samples).clamp(1, 64);
    let Some(pid) = resolve_person_id(person_id, &host.session, &host.db) else {
        return failed_view("no_player", eff_samples, 0, Some(mode.as_str()));
    };
    let Some(person) = host.db.people.get(pid) else {
        return failed_view("no_player", eff_samples, 0, Some(mode.as_str()));
    };
    let Some(gd) = host.game_data.as_deref() else {
        return failed_view("no_player", eff_samples, 0, Some(mode.as_str()));
    };

    let max_realm = gd.realms.len().saturating_sub(1);
    let realm = person.realm_index.clamp(0, max_realm as i64) as usize;
    if mode == BenchmarkTierMode::PlusOne && realm >= max_realm {
        return failed_view(
            "max_realm_no_plus_one",
            eff_samples,
            realm as i32,
            Some(mode.as_str()),
        );
    }
    let abs_season = resolve_clock_abs_season(host.year, host.season, &host.db);
    let graphs = host.cached_compile_graphs_for(person_id);
    let bench_ctx = FightCompileContext {
        situation: Some("foreseen"),
        for_ranking: true,
        ..FightCompileContext::default()
    };
    let build_json = person_to_sim_build_full_with_ctx(person, &host.db, gd, graphs, bench_ctx);
    let build_hash = compute_build_hash(person, realm, &build_json);
    let cache_key = format!(
        "{}|{build_hash}|{abs_season}|{eff_samples}|{}",
        person.id,
        mode.as_str()
    );
    if let Some(hit) = cache_get(host.host_uid, &cache_key) {
        return hit;
    }

    let Ok((k, lib)) = get_or_compile_combat_env_arc(gd) else {
        return failed_view(
            "compile_failed",
            eff_samples,
            realm as i32,
            Some(mode.as_str()),
        );
    };
    let Ok(prof_a_raw) =
        compile_person_profile_with_ctx(person, &host.db, gd, &k, &lib, graphs, bench_ctx)
    else {
        return failed_view(
            "compile_failed",
            eff_samples,
            realm as i32,
            Some(mode.as_str()),
        );
    };
    let prof_a = Arc::new(prof_a_raw);
    let run_ref_at = |bucket: &str, target_realm: usize, mode_tag: Option<&str>| {
        compile_reference_profile(gd, &k, bucket, target_realm).map_or_else(
            empty_failed_bucket,
            |rf| {
                let pfx = match mode_tag {
                    Some(tag) => format!(
                        "bench:{}:{tag}:{bucket}:{target_realm}:{abs_season}:{build_hash}",
                        person.id
                    ),
                    None => format!(
                        "bench:{}:{bucket}:{target_realm}:{abs_season}:{build_hash}",
                        person.id
                    ),
                };
                run_bucket(&k, &prof_a, &Arc::new(rf), &pfx, eff_samples)
            },
        )
    };

    let out = match mode {
        BenchmarkTierMode::Peer => {
            let (typ_bucket, top_bucket) = (
                run_ref_at("typical", realm, None),
                run_ref_at("top_end", realm, None),
            );
            let ok = typ_bucket.ok && top_bucket.ok;
            CombatBenchmarkView {
                ok,
                cached: false,
                exclude_consumables: true,
                realm_index: realm as i32,
                season: abs_season.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
                samples: eff_samples,
                build_hash,
                reason: (!ok).then(|| "missing_reference_fighters".to_owned()),
                typical: Some(typ_bucket),
                top_end: Some(top_bucket),
                tier_mode: Some("peer".to_owned()),
                target_realm_index: Some(realm as i32),
                ladder_steps: None,
            }
        }
        BenchmarkTierMode::PlusOne => {
            let target_realm = realm + 1;
            let (typ_bucket, top_bucket) = (
                run_ref_at("typical", target_realm, Some("plus_one")),
                run_ref_at("top_end", target_realm, Some("plus_one")),
            );
            let ok = typ_bucket.ok && top_bucket.ok;
            CombatBenchmarkView {
                ok,
                cached: false,
                exclude_consumables: true,
                realm_index: realm as i32,
                season: abs_season.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
                samples: eff_samples,
                build_hash,
                reason: (!ok).then(|| "missing_reference_fighters".to_owned()),
                typical: Some(typ_bucket),
                top_end: Some(top_bucket),
                tier_mode: Some("plus_one".to_owned()),
                target_realm_index: Some(target_realm as i32),
                ladder_steps: None,
            }
        }
        BenchmarkTierMode::Ladder => {
            let mut steps = Vec::with_capacity(max_realm + 1);
            for r_step in 0..=max_realm {
                let typ_b = run_ref_at("typical", r_step, Some("ladder"));
                let top_b = run_ref_at("top_end", r_step, Some("ladder"));
                steps.push(BenchmarkLadderStepDto {
                    realm_index: r_step as i32,
                    realm_name: realm_display_name(Some(gd), r_step as i64),
                    typical: typ_b,
                    top_end: top_b,
                });
            }
            let ok = !steps.is_empty() && steps.iter().all(|s| s.typical.ok && s.top_end.ok);
            let own_step = steps.get(realm);
            CombatBenchmarkView {
                ok,
                cached: false,
                exclude_consumables: true,
                realm_index: realm as i32,
                season: abs_season.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
                samples: eff_samples,
                build_hash,
                reason: (!ok).then(|| "missing_reference_fighters".to_owned()),
                typical: own_step.map(|s| s.typical.clone()),
                top_end: own_step.map(|s| s.top_end.clone()),
                tier_mode: Some("ladder".to_owned()),
                target_realm_index: Some(max_realm as i32),
                ladder_steps: Some(steps),
            }
        }
    };
    if out.ok {
        cache_put(host.host_uid, cache_key, out.clone());
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_core::{IdKey, PersonId};

    #[test]
    fn wilson_ci_never_collapses_to_zero_at_extremes() {
        let (s_all, ci_all) = wilson_ci_half_pct(24, 0, 24);
        assert_eq!(s_all, 100.0);
        assert!(ci_all > 5.0 && ci_all < 20.0);
        let (s_zero, ci_zero) = wilson_ci_half_pct(0, 0, 24);
        assert_eq!((s_zero, ci_zero), (0.0, ci_all));
        let (s_half, ci_half) = wilson_ci_half_pct(12, 0, 24);
        assert_eq!(s_half, 50.0);
        assert!(ci_half > ci_all);
    }

    #[test]
    fn benchmark_missing_player_and_cache_hit_preserve_sim_hash() {
        let mut host = SimHost::new(99);
        let miss = run_combat_benchmark(&host, None, Some(8));
        assert!(
            !miss.ok && miss.reason.as_deref() == Some("no_player") && miss.exclude_consumables
        );

        let pid = PersonId::from_raw(1).expect("pid");
        host.session.player_id = pid.to_string();
        host.db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: "Tester".to_owned(),
                alive: true,
                is_player: true,
                realm_index: 1,
                ..PersonRecord::default()
            },
        );
        host.game_data = Some(crate::views::world_map_w13_tests::shared_game_data());
        let (hash0, rng0) = (host.sim_hash(), host.rng.state());

        let first = run_combat_benchmark(&host, None, Some(4));
        let second = run_combat_benchmark(&host, None, Some(4));
        assert!(first.ok && second.ok, "first={first:?} second={second:?}");
        assert!(!first.cached && second.cached);
        assert_eq!((first.samples, &second.build_hash), (4, &first.build_hash));
        assert_eq!((host.sim_hash(), host.rng.state()), (hash0, rng0));
        clear_benchmark_cache_for_host(host.host_uid);
    }

    #[test]
    fn b8_benchmark_ignores_saved_fight_prep_ambush_and_pure_arena() {
        let gd = crate::views::world_map_w13_tests::shared_game_data();
        let pid = PersonId::from_raw(1).expect("pid");
        let diag_id = gd
            .crafting_diagrams
            .diagrams
            .iter()
            .next()
            .map(|(_, k, _)| k.to_owned())
            .expect("at least one diagram");
        let base_person = PersonRecord {
            id: pid.to_string(),
            name: "BenchTester".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 2,
            diagram_preset_foreseen: Some(sim_data::PersonDiagramRecord {
                id: diag_id.clone(),
                level: 2,
                lay: true,
                ..sim_data::PersonDiagramRecord::default()
            }),
            known_diagrams: vec![serde_json::json!({ "id": diag_id, "level": 2 })],
            prep_choice_presets: Some(serde_json::json!({ "stance": "aggressive" })),
            ..PersonRecord::default()
        };

        let mut clean_host = SimHost::new(77);
        clean_host.session.player_id = pid.to_string();
        clean_host.db.upsert_person(pid, base_person.clone());
        clean_host.game_data = Some(Arc::clone(&gd));

        let mut prep_person = base_person;
        prep_person.extras.insert(
            "fight_prep".to_owned(),
            serde_json::json!({
                "situation": "ambush",
                "pure_arena": true,
                "carried_l4_pts": 80.0,
                "exclude_dao_prep": true,
                "prep_choices": { "stance": "defensive" },
                "second_arts": ["palm_strike"],
                "si_chosen_tag": "sword",
            }),
        );
        let mut dirty_host = SimHost::new(77);
        dirty_host.session.player_id = pid.to_string();
        dirty_host.db.upsert_person(pid, prep_person);
        dirty_host.game_data = Some(gd);

        let clean_res = run_combat_benchmark(&clean_host, None, Some(4));
        let dirty_res = run_combat_benchmark(&dirty_host, None, Some(4));
        assert!(clean_res.ok && dirty_res.ok);
        assert_eq!(clean_res.build_hash, dirty_res.build_hash);
        assert_eq!(clean_res.typical, dirty_res.typical);
        assert_eq!(clean_res.top_end, dirty_res.top_end);
        clear_benchmark_cache_for_host(clean_host.host_uid);
        clear_benchmark_cache_for_host(dirty_host.host_uid);
    }

    #[test]
    fn partial_reference_pool_fails_closed_without_clamping_or_caching_failure() {
        let mut gd = (*crate::views::world_map_w13_tests::shared_game_data()).clone();
        if let Some(typ) = gd.combat_reference_fighters.fighters.get_mut("typical") {
            typ.truncate(1);
        }
        let pid = PersonId::from_raw(1).expect("pid");
        let mut host = SimHost::new(88);
        host.session.player_id = pid.to_string();
        host.db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: "PartialPoolTester".to_owned(),
                alive: true,
                is_player: true,
                realm_index: 0,
                ..PersonRecord::default()
            },
        );
        host.game_data = Some(Arc::new(gd));

        for mode in ["plus_one", "ladder"] {
            let r1 = run_combat_benchmark_with_mode(&host, None, Some(2), Some(mode));
            assert!(!r1.ok, "mode={mode} must fail closed on missing realm");
            assert_eq!(
                r1.reason.as_deref(),
                Some("missing_reference_fighters"),
                "mode={mode}"
            );
            assert!(!r1.cached, "mode={mode} first call must not be cached");

            let r2 = run_combat_benchmark_with_mode(&host, None, Some(2), Some(mode));
            assert!(!r2.ok, "mode={mode} second call must still fail closed");
            assert!(
                !r2.cached,
                "mode={mode} failed result must NOT be cached across calls"
            );
        }
        clear_benchmark_cache_for_host(host.host_uid);
    }
}
