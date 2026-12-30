//! Reference-dummy Sample Spar (`T-011`) and Heavenly Tribulation wave playback builder (`T-024`)
//! split from `views/fight.rs` to keep every file `<= 780` LOC.

use std::cell::Cell;
use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::{FightPlaybackView, LogRowDto, MissedCastDto, U64Str};
use sim_combat::compiler::compile_sim_build_json;
use sim_combat::engine::run_fight;
use sim_combat::types::{Constants, FightOptions, FightResult, LogKind, Profile, Setup, SideEnd};
use sim_core::{Breakdown, OrdMap};
use sim_data::{GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use crate::views::fight::fight_compile::{
    CompileGraphs, FightCompileContext, compile_person_profile_with_ctx,
    get_or_compile_combat_env_arc,
};
use crate::views::fight::{FighterLookBuildCtx, build_fighter_look_with_ctx, sfx_for_kind};
use crate::views::{len_u32, realm_display_name, resolve_person_id};

fn log_kind_str(kind: LogKind) -> &'static str {
    match kind {
        LogKind::Pulse => "pulse",
        LogKind::Art => "art",
        LogKind::Hit => "hit",
        LogKind::Tick => "tick",
        LogKind::QiTick => "qi_tick",
        LogKind::Stacks => "stacks",
        LogKind::Status => "status",
        LogKind::Soul => "soul",
        LogKind::Cleanse => "cleanse",
        LogKind::Effect => "effect",
        LogKind::Bank => "bank",
        LogKind::Cull => "cull",
        LogKind::Down => "down",
        LogKind::Escape => "escape",
        LogKind::Step => "step",
        LogKind::Movement => "movement",
        LogKind::Meter => "meter",
        LogKind::Empower => "empower",
        LogKind::Reflect => "reflect",
        LogKind::Return => "return",
        LogKind::Feed => "feed",
        LogKind::TalWard => "tal_ward",
        LogKind::PbStart => "pb_start",
        LogKind::PbInterrupt => "pb_interrupt",
        LogKind::Fatigue => "fatigue",
        LogKind::Evade => "evade",
        LogKind::Rhythm => "rhythm",
        LogKind::Miss => "miss",
    }
}

fn collect_missed_casts(side: &str, end: &SideEnd) -> Vec<MissedCastDto> {
    end.art_misses
        .iter()
        .map(|(_, entry)| {
            let mut by_reason: BTreeMap<String, u32> = BTreeMap::new();
            for (reason, &cnt) in entry.by_reason.iter() {
                if cnt > 0 {
                    let key = reason.trim();
                    if !key.is_empty() {
                        *by_reason.entry(key.to_owned()).or_insert(0) += cnt as u32;
                    }
                }
            }
            let mut count: u32 = by_reason.values().copied().sum();
            let first_clean = entry.first_reason.trim();
            if count == 0 && !first_clean.is_empty() {
                by_reason.insert(first_clean.to_owned(), 1);
                count = 1;
            }
            MissedCastDto {
                side: side.to_owned(),
                art_id: entry.art_id.clone(),
                first_reason: entry.first_reason.clone(),
                first_t_ms: entry.first_t_ms as i32,
                count,
                by_reason: (!by_reason.is_empty()).then_some(by_reason),
            }
        })
        .collect()
}

/// Bundled inputs for [`build_playback_from_result`] (keeps arg count lean, zero `#[allow]`).
pub(crate) struct PlaybackBuildArgs<'a> {
    pub fight_id: String,
    pub seed: u64,
    pub res: &'a FightResult,
    pub a_rec: &'a PersonRecord,
    pub b_rec: &'a PersonRecord,
    pub pa: &'a Profile,
    pub pb: &'a Profile,
    pub k: &'a Constants,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub tribulation_boss_id: Option<&'a str>,
    pub ironman_lethal: bool,
    pub lang: crate::views::Lang,
}

/// Converts a completed [`FightResult`] and both compiled fighter profiles into a replayable
/// [`FightPlaybackView`] (shared by Sample Spar and Heavenly Tribulation waves).
#[must_use]
pub(crate) fn build_playback_from_result(args: PlaybackBuildArgs<'_>) -> FightPlaybackView {
    let PlaybackBuildArgs {
        fight_id,
        seed,
        res,
        a_rec,
        b_rec,
        pa,
        pb,
        k,
        db,
        gd,
        tribulation_boss_id,
        ironman_lethal,
        lang,
    } = args;
    let mut vfx_set: OrdMap<String, ()> = OrdMap::new();
    let mut sfx_set: OrdMap<String, ()> = OrdMap::new();
    let log_rows: Vec<LogRowDto> = res
        .log
        .iter()
        .enumerate()
        .map(|(idx, row)| {
            let kind = log_kind_str(row.kind);
            let vfx_recipe_key =
                if !row.name.is_empty() && gd.vfx_recipes.get_by_key(&row.name).is_some() {
                    vfx_set.insert(row.name.clone(), ());
                    Some(row.name.clone())
                } else {
                    None
                };
            let sfx_cue_key = sfx_for_kind(row.kind).map(|s| {
                sfx_set.insert(s.to_owned(), ());
                s.to_owned()
            });
            LogRowDto {
                index: len_u32(idx),
                t_ms: row.t as i32,
                kind: kind.to_owned(),
                side: row.side.to_string(),
                other: row.other.map(|c| c.to_string()),
                hit_kind: row.hit_kind.clone(),
                name: row.name.clone(),
                values: row.v[..row.nv].to_vec(),
                vfx_recipe_key,
                sfx_cue_key,
            }
        })
        .collect();

    let missed_casts = collect_missed_casts("A", &res.a_end)
        .into_iter()
        .chain(collect_missed_casts("B", &res.b_end))
        .collect();

    let mut bd_a = Breakdown::new("fight.side_a.dealt");
    bd_a.base("dealt", res.a_end.dealt);
    let mut bd_b = Breakdown::new("fight.side_b.dealt");
    bd_b.base("dealt", res.b_end.dealt);

    let side_a = Box::new(build_fighter_look_with_ctx(
        "A",
        a_rec,
        &res.a_end,
        FighterLookBuildCtx {
            db,
            gd: Some(gd),
            tribulation_boss_id: None,
            profile_ctx: Some((pa, k)),
            log: &res.log,
        },
    ));
    let side_b = Box::new(build_fighter_look_with_ctx(
        "B",
        b_rec,
        &res.b_end,
        FighterLookBuildCtx {
            db,
            gd: Some(gd),
            tribulation_boss_id,
            profile_ctx: Some((pb, k)),
            log: &res.log,
        },
    ));
    let realm_gap_omen = Some(
        crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life::compute_realm_gap_omen(
            a_rec.realm_index,
            b_rec.realm_index,
            side_a.combat_power.or(a_rec.power),
            side_b.combat_power.or(b_rec.power),
            ironman_lethal,
            lang,
        ),
    );

    FightPlaybackView {
        fight_id,
        seed: U64Str::from_u64(seed),
        win_code: res.win_code().to_owned(),
        ending: res.ending,
        duration_ms: res.t_ms as i32,
        side_a,
        side_b,
        log_rows,
        autopsy: vec![bd_a, bd_b],
        missed_casts,
        vfx_recipe_keys: vfx_set.keys().cloned().collect(),
        sfx_cue_keys: sfx_set.keys().cloned().collect(),
        realm_gap_omen,
    }
}

/// Bundled inputs for [`run_sample_spar_with_graphs`].
pub(crate) struct SampleSparArgs<'a> {
    pub fight_id: String,
    pub opponent_tier: &'a str,
    pub exclude_consumables: bool,
    pub seed: u64,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub graphs: CompileGraphs<'a>,
    pub locale: &'a str,
}

/// Runs a deterministic Sample Spar against the realm-matched `"typical"` or `"top_end"`
/// reference fighter (`T-011`, v1 `GameQuery.watch_sample_spar`).
///
/// Defaults to pure-arena (`exclude_consumables = true`) matching `CombatBenchmark`;
/// `exclude_consumables = false` runs a zero-consume Practice Prep sandbox without mutating
/// `WorldDb`, `SessionState`, or `SimHost::rng`.
pub(crate) fn run_sample_spar_with_graphs(
    args: SampleSparArgs<'_>,
) -> Result<FightPlaybackView, String> {
    let SampleSparArgs {
        fight_id,
        opponent_tier,
        exclude_consumables,
        seed,
        session,
        db,
        gd,
        graphs,
        locale,
    } = args;
    let norm_tier = opponent_tier.trim().to_ascii_lowercase();
    if !matches!(norm_tier.as_str(), "typical" | "top_end") {
        return Err(format!(
            "Unknown sample spar opponent_tier '{opponent_tier}' (expected 'typical' or 'top_end')."
        ));
    }
    let a_id = resolve_person_id(None, session, db)
        .or_else(|| db.living().first().copied())
        .ok_or("no active fighter A in WorldDb")?;
    let a_rec = db.people.get(a_id).ok_or("fighter A missing")?;
    let realm = a_rec
        .realm_index
        .clamp(0, gd.realms.len().saturating_sub(1) as i64) as usize;

    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    let compile_ctx = FightCompileContext {
        situation: Some("foreseen"),
        for_ranking: exclude_consumables,
        force_allow_consumables: !exclude_consumables,
        ..FightCompileContext::default()
    };
    let pa = compile_person_profile_with_ctx(a_rec, db, gd, &k, &lib, graphs, compile_ctx)?;
    let list = gd
        .combat_reference_fighters
        .fighters
        .get(&norm_tier)
        .ok_or_else(|| format!("missing reference fighters for tier '{norm_tier}'"))?;
    let entry = list
        .get(realm.min(list.len().saturating_sub(1)))
        .ok_or_else(|| format!("missing reference fighter for tier '{norm_tier}' realm {realm}"))?;
    let pb = compile_sim_build_json(&k, &sim_world::economy::data_val_to_json(entry))?;

    let realm_name = realm_display_name(Some(gd), realm as i64);
    let b_rec = PersonRecord {
        id: format!("ref_dummy:{norm_tier}:{realm}"),
        name: if norm_tier == "top_end" {
            format!("Top-End {realm_name} Reference")
        } else {
            format!("Typical {realm_name} Reference")
        },
        realm_index: realm as i64,
        stage: if norm_tier == "top_end" { 2 } else { 1 },
        alive: true,
        ..PersonRecord::default()
    };

    let opt = FightOptions {
        fixed_order: false,
        log_enabled: true,
        track_telemetry: true,
        setup: Setup::default(),
    };
    let res = run_fight(&pa, &pb, &k, seed, &opt);
    Ok(build_playback_from_result(PlaybackBuildArgs {
        fight_id,
        seed,
        res: &res,
        a_rec,
        b_rec: &b_rec,
        pa: &pa,
        pb: &pb,
        k: &k,
        db,
        gd,
        tribulation_boss_id: None,
        ironman_lethal: false,
        lang: crate::views::Lang::of(locale),
    }))
}

/// Builds a synthetic [`PersonRecord`] for a Heavenly Tribulation boss wave replay (`T-024`).
#[must_use]
pub(crate) fn tribulation_boss_person_record(
    boss_id: &str,
    boss_name: &str,
    realm_index: i64,
) -> PersonRecord {
    let mut rec = PersonRecord {
        id: boss_id.to_owned(),
        name: if boss_name.trim().is_empty() {
            boss_id.to_owned()
        } else {
            boss_name.to_owned()
        },
        alive: true,
        realm_index: realm_index.max(0),
        stage: 3,
        ..PersonRecord::default()
    };
    rec.extras
        .insert("is_tribulation".to_owned(), Value::Bool(true));
    rec.extras.insert(
        "tribulation_boss_id".to_owned(),
        Value::String(boss_id.to_owned()),
    );
    rec
}

#[derive(Default)]
struct RecordingSlot {
    active: bool,
    playbacks: Vec<FightPlaybackView>,
}

thread_local! {
    static PENDING_TRIB_PLAYBACKS: Cell<RecordingSlot> = const {
        Cell::new(RecordingSlot {
            active: false,
            playbacks: Vec::new(),
        })
    };
}

/// RAII scope active during `SimHost::dispatch_domain_command` to capture recorded
/// tribulation wave playbacks without altering `ActionCtx` signatures (`T-024`, `RC-W4R5-07`).
pub(crate) struct TribPlaybackScope {
    prev_active: bool,
    prev_playbacks: Vec<FightPlaybackView>,
    restored: bool,
}

impl TribPlaybackScope {
    #[must_use]
    pub(crate) fn enter() -> Self {
        let (prev_active, prev_playbacks) = PENDING_TRIB_PLAYBACKS.with(|cell| {
            let mut slot = cell.take();
            let prev_active = slot.active;
            let prev_playbacks = std::mem::take(&mut slot.playbacks);
            slot.active = true;
            cell.set(slot);
            (prev_active, prev_playbacks)
        });
        Self {
            prev_active,
            prev_playbacks,
            restored: false,
        }
    }

    #[must_use]
    pub(crate) fn take(mut self) -> Vec<FightPlaybackView> {
        self.restored = true;
        let prev_active = self.prev_active;
        let prev_playbacks = std::mem::take(&mut self.prev_playbacks);
        PENDING_TRIB_PLAYBACKS.with(|cell| {
            let mut slot = cell.take();
            slot.active = prev_active;
            let out = std::mem::replace(&mut slot.playbacks, prev_playbacks);
            cell.set(slot);
            out
        })
    }
}

impl Drop for TribPlaybackScope {
    fn drop(&mut self) {
        if self.restored {
            return;
        }
        let prev_active = self.prev_active;
        let prev_playbacks = std::mem::take(&mut self.prev_playbacks);
        PENDING_TRIB_PLAYBACKS.with(|cell| {
            let mut slot = cell.take();
            slot.active = prev_active;
            slot.playbacks = prev_playbacks;
            cell.set(slot);
        });
    }
}

#[must_use]
pub(crate) fn is_recording_trib_playbacks() -> bool {
    PENDING_TRIB_PLAYBACKS.with(|cell| {
        let slot = cell.take();
        let active = slot.active;
        cell.set(slot);
        active
    })
}

pub(crate) fn push_recorded_trib_playback(view: FightPlaybackView) {
    PENDING_TRIB_PLAYBACKS.with(|cell| {
        let mut slot = cell.take();
        if slot.active {
            slot.playbacks.push(view);
        }
        cell.set(slot);
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_combat::types::ArtMissEntry;

    #[test]
    fn collect_missed_casts_trims_and_merges_whitespace_reasons() {
        let mut end = SideEnd::default();
        let mut entry = ArtMissEntry {
            art_id: "ash-rebirth".to_owned(),
            first_reason: "no_qi".to_owned(),
            first_t_ms: 4200,
            by_reason: sim_core::OrdMap::new(),
        };
        entry.by_reason.insert(" no_qi ".to_owned(), 2);
        entry.by_reason.insert("no_qi".to_owned(), 3);
        entry.by_reason.insert("   ".to_owned(), 4);
        entry.by_reason.insert("sealed".to_owned(), 0);
        end.art_misses.insert("ash-rebirth".to_owned(), entry);

        let rows = collect_missed_casts("A", &end);
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].count, 5);
        let mut want = BTreeMap::new();
        want.insert("no_qi".to_owned(), 5);
        assert_eq!(rows[0].by_reason, Some(want.clone()));

        let look = build_fighter_look_with_ctx(
            "A",
            &PersonRecord::default(),
            &end,
            FighterLookBuildCtx {
                db: &WorldDb::default(),
                gd: None,
                tribulation_boss_id: None,
                profile_ctx: None,
                log: &[],
            },
        );
        assert_eq!(look.missed_casts_by_reason, Some(want));
    }
}
