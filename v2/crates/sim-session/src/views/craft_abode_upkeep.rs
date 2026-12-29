//! Real seasonal abode upkeep readout for [`sim_api::AbodeDetailView`] (`RC-W2D-08` / `F-10B`).
//!
//! Computes base housing (`grade_upkeep` or non-exempt settlement `rent`) + active
//! Earth-discounted Layer-1 upkept works + `compute_player_formations_yearly_upkeep / 4.0`.

use serde_json::Value;
use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord, PlaceRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_state::WorldDb;

/// Computes live seasonal abode upkeep (LT/season) for `AbodeDetailView`.
#[must_use]
pub(super) fn compute_real_abode_upkeep_lt(
    db: &WorldDb,
    gd: Option<&GameData>,
    person: Option<&PersonRecord>,
    place: Option<&PlaceRecord>,
    eff_grade: i64,
    has_abode: bool,
    is_rented: bool,
) -> f64 {
    let (Some(p), true) = (person, has_abode) else {
        return 0.0;
    };
    if let Some(d) = gd {
        sim_world::provinces::cave_abode::init_cave_abode_from_gd(d);
    }
    let tho = LinhCan::from_person(p).purity("tho").max(0.0);
    let tho_cut_per = gd
        .and_then(|d| {
            d.map_works
                .config
                .get("tho_upkeep_cut_per_purity")
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(0.004);
    let cut = (tho * tho_cut_per).clamp(0.0, 0.9);
    let base_housing = if !is_rented && place.is_some_and(|pl| pl.kind.as_deref() == Some("abode"))
    {
        sim_world::provinces::cave_abode::grade_upkeep(eff_grade, p.realm_index, tho) as f64
    } else if let Some(res) =
        place.and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&p.id)?.as_object())
    {
        if res.get("own").and_then(Value::as_bool) == Some(true)
            || res.get("origin").and_then(Value::as_bool) == Some(true)
            || res.get("sect_housing").and_then(Value::as_bool) == Some(true)
        {
            0.0
        } else {
            res.get("rent")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .round()
                .max(0.0)
        }
    } else {
        0.0
    };
    let mut works_upkeep = 0.0_f64;
    if let Some(pl) = place
        && let Some(mine) = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("layer1")?.get(&p.id)?.as_object())
    {
        for (wid, entry) in mine {
            if wid == "formations"
                || entry.get("left").and_then(Value::as_bool) == Some(true)
                || sim_world::provinces::is_layer1_work_dormant(
                    pl.qi.as_ref(),
                    &p.id,
                    p.extras.get("dormant_works"),
                    wid,
                )
            {
                continue;
            }
            let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
            if lv <= 0 {
                continue;
            }
            let base_id = sim_world::provinces::abode_land::work_base_id(wid);
            let per = if let Some(d) = gd {
                match sim_world::provinces::cave_abode::work_def(d, base_id) {
                    Some(w) if w.get("kind").and_then(DataVal::as_str) == Some("upkept") => {
                        w.get("upkeep").and_then(DataVal::as_f64).unwrap_or(0.0)
                    }
                    _ => 0.0,
                }
            } else {
                match base_id {
                    "focus_array" | "earth_fire_furnace" => 3.0,
                    "talisman_altar" => 2.0,
                    "beast_pen" => 4.0,
                    _ => 0.0,
                }
            };
            if per > 0.0 {
                let raw = gmath::snappedf(per * (lv as f64) * (1.0 - cut), 0.000_001);
                if raw > 0.0 {
                    works_upkeep += raw.ceil().max(1.0);
                }
            }
        }
    }
    let form_seasonal = gd.map_or(0.0, |d| {
        crate::ticker::helpers::helpers_abode_upkeep::compute_player_formations_yearly_upkeep(
            db, d, p,
        ) as f64
            / 4.0
    });
    base_housing + works_upkeep + form_seasonal
}
