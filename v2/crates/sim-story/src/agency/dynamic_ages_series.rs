//! Formula F annual telemetry series helpers split from `dynamic_ages_ruins.rs`.

use serde_json::{Map, Value, json};

use super::dynamic_ages::AnnualSeriesSnapshot;

const SERIES_FLOW_COLS: [&str; 6] = [
    "births",
    "deaths_nat",
    "deaths_viol",
    "high_bt_4s",
    "gdp_turnover",
    "auction_vol",
];

/// Formula F deterministic 5-year downsampling retaining `recent_annual` single-year rows
/// and capping total points at `max_points`, preserving `min()` on `commons_min_cover`.
pub fn downsample_annual_series(
    series: &mut Map<String, Value>,
    recent_annual: usize,
    max_points: usize,
) {
    while let Some(res_arr) = series.get("resolution_years").and_then(Value::as_array) {
        let mut annual_count = 0usize;
        let mut first_annual: Option<usize> = None;
        for (i, v) in res_arr.iter().enumerate() {
            if v.as_i64().unwrap_or(1) == 1 {
                if first_annual.is_none() {
                    first_annual = Some(i);
                }
                annual_count += 1;
            }
        }
        let Some(first) = first_annual else {
            break;
        };
        if annual_count < recent_annual + 5 || first + 4 >= res_arr.len() {
            break;
        }
        // Only fold 5 consecutive single-year rows (`RC04-P2-18`).
        if !(first..first + 5).all(|i| res_arr[i].as_i64().unwrap_or(1) == 1) {
            break;
        }
        fold_series_slice(series, first, 5);
    }
    while series
        .get("years")
        .and_then(Value::as_array)
        .is_some_and(|a| a.len() > max_points)
    {
        if series
            .get("years")
            .and_then(Value::as_array)
            .map_or(0, Vec::len)
            < 2
        {
            break;
        }
        fold_series_slice(series, 0, 2);
    }
}

/// Appends one full 16-column annual telemetry row (plus `high_bt_4s`) into `series`.
pub(super) fn push_series_row(
    series: &mut Map<String, Value>,
    year: i32,
    accum: &Map<String, Value>,
    snap: &AnnualSeriesSnapshot,
) {
    let prev_len = series
        .get("years")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    if prev_len > 0 {
        left_pad_all_columns(series, prev_len);
    }
    let u64_of = |k: &str| accum.get(k).and_then(Value::as_u64).unwrap_or(0);
    let f64_of = |k: &str, d: f64| accum.get(k).and_then(Value::as_f64).unwrap_or(d);
    let raw_cov = accum
        .get("commons_min_cover")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(snap.live_commons_min_cover);
    let cov = sim_core::gmath::snappedf(raw_cov.max(0.0), 0.001);
    for (k, v) in [
        ("years", json!(year)),
        ("living_pop", json!(snap.living_pop)),
        ("realm_counts", json!(snap.realm_counts)),
        ("births", json!(u64_of("births"))),
        ("deaths_nat", json!(u64_of("deaths_nat"))),
        ("deaths_viol", json!(u64_of("deaths_viol"))),
        ("high_bt_4s", json!(u64_of("high_bt_4s"))),
        ("money_supply", json!(snap.money_supply)),
        ("gdp_turnover", json!(f64_of("gdp_turnover", 0.0))),
        ("avg_price_idx", json!(snap.avg_price_idx)),
        ("commons_min_cover", json!(cov)),
        ("auction_vol", json!(f64_of("auction_vol", 0.0))),
        ("active_wars", json!(snap.active_wars)),
        ("active_arcs", json!(snap.active_arcs)),
        ("era_ids", json!(snap.era_id)),
        ("top_sects", Value::Array(snap.top_sects.clone())),
        ("resolution_years", json!(1)),
    ] {
        if let Some(arr) = series.get_mut(k).and_then(Value::as_array_mut) {
            arr.push(v);
        } else {
            series.insert(k.to_owned(), Value::Array(vec![v]));
        }
    }
}

fn left_pad_column(series: &mut Map<String, Value>, key: &str, target_len: usize, pad: &Value) {
    if let Some(arr) = series.get_mut(key).and_then(Value::as_array_mut) {
        if arr.len() < target_len {
            let mut padded = vec![pad.clone(); target_len - arr.len()];
            padded.append(arr);
            *arr = padded;
        }
    } else {
        series.insert(key.to_owned(), Value::Array(vec![pad.clone(); target_len]));
    }
}

fn left_pad_all_columns(series: &mut Map<String, Value>, target_len: usize) {
    for (col, pad) in [
        ("resolution_years", json!(1)),
        ("living_pop", json!(0)),
        ("realm_counts", json!([0, 0, 0, 0, 0])),
        ("births", json!(0)),
        ("deaths_nat", json!(0)),
        ("deaths_viol", json!(0)),
        ("high_bt_4s", json!(0)),
        ("money_supply", json!(0)),
        ("gdp_turnover", json!(0.0)),
        ("avg_price_idx", json!(1.0)),
        ("commons_min_cover", json!(2.0)),
        ("auction_vol", json!(0.0)),
        ("active_wars", json!(0)),
        ("active_arcs", json!(0)),
        ("era_ids", json!("great_compact")),
        ("top_sects", json!([])),
    ] {
        left_pad_column(series, col, target_len, &pad);
    }
}

fn fold_series_slice(series: &mut Map<String, Value>, start: usize, count: usize) {
    let years_len = series
        .get("years")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    if years_len == 0 || count == 0 || start + count > years_len {
        return;
    }
    left_pad_all_columns(series, years_len);
    if let Some(arr) = series.get_mut("years").and_then(Value::as_array_mut)
        && start + count <= arr.len()
    {
        let mid = arr[start + count / 2].clone();
        arr.splice(start..start + count, [mid]);
    }
    for col in [
        "living_pop",
        "realm_counts",
        "money_supply",
        "avg_price_idx",
        "active_wars",
        "active_arcs",
        "era_ids",
        "top_sects",
    ] {
        if let Some(arr) = series.get_mut(col).and_then(Value::as_array_mut)
            && start + count <= arr.len()
        {
            let k = arr[start + count - 1].clone();
            arr.splice(start..start + count, [k]);
        }
    }
    if let Some(res) = series
        .get_mut("resolution_years")
        .and_then(Value::as_array_mut)
        && start + count <= res.len()
    {
        let s: i64 = res[start..start + count]
            .iter()
            .map(|v| v.as_i64().unwrap_or(1))
            .sum();
        res.splice(start..start + count, [json!(s)]);
    }
    for col in SERIES_FLOW_COLS {
        if let Some(arr) = series.get_mut(col).and_then(Value::as_array_mut)
            && start + count <= arr.len()
        {
            let sum: f64 = arr[start..start + count]
                .iter()
                .map(|v| {
                    v.as_f64()
                        .or_else(|| v.as_i64().map(|n| n as f64))
                        .unwrap_or(0.0)
                })
                .sum();
            arr.splice(
                start..start + count,
                [json!((sum / count as f64).round() as i64)],
            );
        }
    }
    if let Some(cov) = series
        .get_mut("commons_min_cover")
        .and_then(Value::as_array_mut)
        && start + count <= cov.len()
    {
        let m = cov[start..start + count]
            .iter()
            .filter_map(Value::as_f64)
            .fold(f64::INFINITY, f64::min);
        cov.splice(
            start..start + count,
            [json!(if m.is_finite() { m } else { 2.0 })],
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_core::PersonId;
    use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

    #[test]
    fn full_16_column_series_formula_f_averages_flows_and_left_pads() {
        let mut series = Map::new();
        for i in 0..210_i32 {
            let off = (i % 5) as u64;
            let acc: Map<String, Value> = [
                ("births", json!(10 + off)),
                ("deaths_nat", json!(4 + off)),
                ("deaths_viol", json!(1 + off)),
                ("high_bt_4s", json!(2 + off)),
                ("gdp_turnover", json!(100.0 + (off as f64) * 10.0)),
                ("auction_vol", json!(50.0 + (off as f64) * 5.0)),
                ("commons_min_cover", json!(if i == 2 { 0.75 } else { 2.5 })),
            ]
            .into_iter()
            .map(|(k, v)| (k.to_owned(), v))
            .collect();
            let snap = AnnualSeriesSnapshot {
                living_pop: 500 + i as u64,
                realm_counts: [400, 70, 20, 8, 2 + (i as u64 % 3)],
                money_supply: 100_000 + i64::from(i) * 10,
                avg_price_idx: 1.0 + f64::from(i % 5) * 0.01,
                live_commons_min_cover: 2.0,
                active_wars: (i % 4) as u64,
                active_arcs: (i % 7) as u64,
                era_id: if i < 5 {
                    "great_compact"
                } else {
                    "golden_trade"
                }
                .to_owned(),
                top_sects: vec![json!(["s1", 50_000, 42, 1200 + i, 3])],
            };
            push_series_row(&mut series, 1200 + i, &acc, &snap);
        }
        downsample_annual_series(&mut series, 200, 250);
        let expected_len = series["years"].as_array().map_or(0, Vec::len);
        assert_eq!(expected_len, 202);
        for k in [
            "years",
            "living_pop",
            "realm_counts",
            "births",
            "deaths_nat",
            "deaths_viol",
            "high_bt_4s",
            "money_supply",
            "gdp_turnover",
            "avg_price_idx",
            "commons_min_cover",
            "auction_vol",
            "active_wars",
            "active_arcs",
            "era_ids",
            "top_sects",
            "resolution_years",
        ] {
            assert_eq!(
                series[k].as_array().map_or(0, Vec::len),
                expected_len,
                "col {k}"
            );
        }
        assert_eq!(series["years"][0], json!(1202));
        assert_eq!(series["resolution_years"][0], json!(5));
        assert_eq!(series["births"][0], json!(12));
        assert_eq!(series["gdp_turnover"][0], json!(120));
        assert_eq!(series["auction_vol"][0], json!(60));
        assert_eq!(series["high_bt_4s"][0], json!(4));
        assert!((series["commons_min_cover"][0].as_f64().unwrap_or(0.0) - 0.75).abs() < 1e-9);
        assert_eq!(series["living_pop"][0], json!(504));
        assert_eq!(series["era_ids"][0], json!("great_compact"));
        let mut legacy = Map::new();
        legacy.insert("years".to_owned(), json!([1200, 1201, 1202]));
        legacy.insert("births".to_owned(), json!([7]));
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db.ledger.set_player_id_raw(Some(p1));
        let _ = db.ledger.mint(
            &Holder::Player,
            5_000.0,
            &MoneyCause::Custom("t".to_owned()),
        );
        let _ = db.ledger.mint(
            &Holder::Pool(MarketKey("s1".to_owned())),
            1_200.0,
            &MoneyCause::Custom("t".to_owned()),
        );
        let init =
            super::super::dynamic_ages::build_initial_annual_series(&db, 1203, "golden_trade");
        assert_eq!(init["money_supply"][0], json!(1200));
        let snap = super::super::dynamic_ages::collect_annual_series_snapshot(
            &db,
            1203,
            "golden_trade",
            None,
        );
        push_series_row(&mut legacy, 1203, &Map::new(), &snap);
        assert_eq!(legacy["births"], json!([0, 0, 7, 0]));
        assert_eq!(
            legacy["era_ids"],
            json!([
                "great_compact",
                "great_compact",
                "great_compact",
                "golden_trade"
            ])
        );
        assert_eq!(legacy["money_supply"], json!([0, 0, 0, 1200]));
    }
}
