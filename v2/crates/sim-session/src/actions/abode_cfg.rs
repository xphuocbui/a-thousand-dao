//! Typed reads of the abode, herb and beast rule tables shared by the abode action modules.

pub(super) fn cfg_f(
    cfg: Option<&sim_core::OrdMap<String, sim_data::DataVal>>,
    k: &str,
    fb: f64,
) -> f64 {
    cfg.and_then(|c| c.get(k)?.as_f64()).unwrap_or(fb)
}

pub(super) fn cfg_i(
    cfg: Option<&sim_core::OrdMap<String, sim_data::DataVal>>,
    k: &str,
    fb: i64,
) -> i64 {
    cfg.and_then(|c| c.get(k)?.as_i64()).unwrap_or(fb)
}

pub(super) fn cfg_list_f(
    cfg: Option<&sim_core::OrdMap<String, sim_data::DataVal>>,
    k: &str,
    i: usize,
    fb: f64,
) -> f64 {
    cfg.and_then(|c| c.get(k)?.as_list())
        .and_then(|l| l.get(i.min(l.len().saturating_sub(1)))?.as_f64())
        .unwrap_or(fb)
}

pub(super) fn cfg_list_i(
    cfg: Option<&sim_core::OrdMap<String, sim_data::DataVal>>,
    k: &str,
    i: usize,
    fb: i64,
) -> i64 {
    cfg.and_then(|c| c.get(k)?.as_list())
        .and_then(|l| l.get(i.min(l.len().saturating_sub(1)))?.as_i64())
        .unwrap_or(fb)
}

pub(super) fn cfg_str_list(v: Option<&sim_data::DataVal>, k: &str) -> Vec<String> {
    v.and_then(|d| d.get(k)?.as_list())
        .map(|l| {
            l.iter()
                .filter_map(sim_data::DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}
