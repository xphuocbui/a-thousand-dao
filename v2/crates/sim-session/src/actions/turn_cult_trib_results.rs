//! Heavenly Tribulation wave result persistence and replay recording (`T-024`)
//! split from `actions/turn_cult_trib.rs` to keep every file `<= 780` LOC.

use serde_json::{Map, Value, json};
use sim_combat::tribulation::{TribulationBossWave, TribulationRunResult};
use sim_combat::tribulation_rules::TribulationStepConfig;
use sim_combat::types::{Constants, Profile};
use sim_data::{GameData, PersonRecord, TribulationBossDef};
use sim_state::WorldDb;

use crate::views::fight::fight_sample_spar::{
    PlaybackBuildArgs, build_playback_from_result, is_recording_trib_playbacks,
    push_recorded_trib_playback, tribulation_boss_person_record,
};

fn wave_ending_slug(cleared: bool, ending: i32) -> &'static str {
    if cleared {
        "victory"
    } else if ending == 0 {
        "ko"
    } else if ending == 1 {
        "time"
    } else if ending == 2 {
        "flight"
    } else {
        "failed"
    }
}

/// Bundled inputs for building and recording a Heavenly Tribulation `last_tribulation_result`.
pub(super) struct TribResultBuildArgs<'a> {
    pub tk_id: i64,
    pub person: &'a PersonRecord,
    pub step: &'a TribulationStepConfig,
    pub drawn: &'a [&'a TribulationBossDef],
    pub waves: &'a [TribulationBossWave],
    pub wave_meta: &'a [(f64, bool)],
    pub player_prof: &'a Profile,
    pub tk_res: &'a TribulationRunResult,
    pub k: &'a Constants,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub sanctuary_prep_mult: f64,
    pub bonus_rest_pulses: usize,
    pub fight_stock_cap: i32,
    pub ironman_lethal: bool,
    pub lang: crate::views::Lang,
}

/// Builds the persisted `last_tribulation_result` JSON including real per-wave `result_waves`
/// and records playable `FightPlaybackView`s into the active `TribPlaybackScope` if present.
#[must_use]
pub(super) fn build_summary_and_record_playbacks(args: TribResultBuildArgs<'_>) -> Value {
    let TribResultBuildArgs {
        tk_id,
        person,
        step,
        drawn,
        waves,
        wave_meta,
        player_prof,
        tk_res,
        k,
        db,
        gd,
        sanctuary_prep_mult,
        bonus_rest_pulses,
        fight_stock_cap,
        ironman_lethal,
        lang,
    } = args;

    let record_replays = is_recording_trib_playbacks();
    let is_ascension = step.id == "hoa_than_to_ascension";
    let wave_count = tk_res.wave_count.max(drawn.len());
    let mut result_waves = Vec::with_capacity(tk_res.waves.len());
    let mut last_replay_id: Option<String> = None;

    for (idx, w) in tk_res.waves.iter().enumerate() {
        let bdef = drawn.get(idx).copied();
        let boss_name = bdef.map_or_else(|| w.boss_id.clone(), |b| b.name.clone());
        let (m_eff, m_capped) = wave_meta.get(idx).copied().unwrap_or((1.0, false));
        let is_last_wave = w.wave == wave_count;
        let is_final_fought_wave = idx + 1 == tk_res.waves.len();
        let is_climax = is_ascension && is_last_wave;
        let phase = if is_climax || (wave_count >= 2 && is_last_wave) {
            2_u32
        } else {
            1_u32
        };
        let main_kind = if is_climax {
            "heavenly_gate".to_owned()
        } else {
            bdef.and_then(|b| {
                b.fields
                    .get("main_kind")
                    .or_else(|| b.fields.get("element"))
                    .and_then(sim_data::DataVal::as_str)
            })
            .filter(|s| !s.trim().is_empty())
            .unwrap_or("thunder")
            .to_owned()
        };

        let replay_id = if record_replays && let Some(bw) = waves.get(idx) {
            let fid = format!("trib_replay_{tk_id}_w{}", w.wave);
            let boss_rec =
                tribulation_boss_person_record(&w.boss_id, &boss_name, step.to_realm_index);
            let playback = build_playback_from_result(PlaybackBuildArgs {
                fight_id: fid.clone(),
                seed: w.fight_seed,
                res: &w.result,
                a_rec: person,
                b_rec: &boss_rec,
                pa: player_prof,
                pb: &bw.profile,
                k,
                db,
                gd,
                tribulation_boss_id: Some(&w.boss_id),
                ironman_lethal,
                lang,
            });
            push_recorded_trib_playback(playback);
            last_replay_id = Some(fid.clone());
            Some(fid)
        } else {
            None
        };

        let secs = ((w.result.t_ms.max(0) as f64) / 100.0).round() / 10.0;
        let mut wave_obj = Map::new();
        wave_obj.insert("wave".to_owned(), json!(w.wave as u32));
        wave_obj.insert("boss_id".to_owned(), json!(w.boss_id));
        wave_obj.insert("boss_name".to_owned(), json!(boss_name));
        wave_obj.insert("phase".to_owned(), json!(phase));
        wave_obj.insert("cleared".to_owned(), json!(w.cleared));
        wave_obj.insert(
            "ending".to_owned(),
            json!(wave_ending_slug(w.cleared, w.result.ending)),
        );
        wave_obj.insert("seconds".to_owned(), json!(secs));
        wave_obj.insert("hp_end".to_owned(), json!(w.health_end.max(0.0)));
        wave_obj.insert("hp_max".to_owned(), json!(w.health_max.max(0.0)));
        wave_obj.insert("qi_end".to_owned(), json!(w.qi_end.max(0.0)));
        wave_obj.insert("qi_max".to_owned(), json!(w.qi_max.max(0.0)));
        wave_obj.insert("main_kind".to_owned(), json!(main_kind));
        wave_obj.insert("m_eff".to_owned(), json!((m_eff * 100.0).round() / 100.0));
        wave_obj.insert("m_capped".to_owned(), json!(m_capped));
        if tk_res.run_pb_charges_start > 0 {
            wave_obj.insert(
                "run_pb_charges".to_owned(),
                json!(w.run_pb_charges_after.max(0) as u32),
            );
            wave_obj.insert(
                "max_pb_charges".to_owned(),
                json!(tk_res.run_pb_charges_start.max(0) as u32),
            );
        }
        if is_final_fought_wave && !tk_res.run_remaining.is_empty() {
            let mut rem_map = Map::new();
            for (rk, rv) in tk_res.run_remaining.iter() {
                if *rv >= 0 {
                    rem_map.insert(rk.clone(), json!(*rv as u32));
                }
            }
            if !rem_map.is_empty() {
                wave_obj.insert("run_remaining".to_owned(), Value::Object(rem_map));
            }
        }
        wave_obj.insert("is_climax".to_owned(), json!(is_climax));
        wave_obj.insert(
            "replay_fight_id".to_owned(),
            replay_id.map_or(Value::Null, Value::String),
        );
        result_waves.push(Value::Object(wave_obj));
    }

    let last_boss_id = if !tk_res.fatal_boss_id.is_empty() {
        tk_res.fatal_boss_id.clone()
    } else {
        drawn.last().map(|b| b.id.clone()).unwrap_or_default()
    };

    json!({
        "step_id": step.id,
        "from_realm": person.realm_index,
        "survived": tk_res.survived,
        "waves_cleared": tk_res.waves_cleared,
        "wave_count": tk_res.wave_count,
        "fatal_wave": tk_res.fatal_wave,
        "fatal_boss_id": tk_res.fatal_boss_id,
        "boss_id": last_boss_id,
        "replay_fight_id": last_replay_id,
        "replay_stored": record_replays && last_replay_id.is_some(),
        "sanctuary_prep_mult": sanctuary_prep_mult,
        "bonus_rest_pulses": bonus_rest_pulses,
        "fight_stock_cap": fight_stock_cap,
        "result_waves": result_waves,
    })
}
