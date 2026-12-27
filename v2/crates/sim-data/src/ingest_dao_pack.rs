//! Packed string decoders for Dao Way `mods_pack`, `nodes_pack`, and `edges_pack`.

use sim_core::{SimError, SimResult};

use crate::defs::{DaoDoEdge, DaoFacetDef, DaoNodeDef, ScopedModDef};

pub(crate) fn parse_dao_mods_pack(pack: &str, way_id: &str) -> SimResult<Vec<Vec<ScopedModDef>>> {
    if pack.is_empty() {
        return Ok(Vec::new());
    }
    let mut rows = Vec::new();
    for (row_idx, raw_line) in pack.split('\n').enumerate() {
        let line = raw_line.strip_suffix('\r').unwrap_or(raw_line);
        if line.is_empty() {
            rows.push(Vec::new());
            continue;
        }
        let mut row = Vec::new();
        for part in line.split(';') {
            if part.is_empty() {
                continue;
            }
            let mut cols = part.split(':');
            let stat = cols.next().unwrap_or("");
            if stat.is_empty() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{way_id}' mods_pack row {row_idx} has empty stat in '{part}'"
                    ),
                });
            }
            let val_s = cols.next().ok_or_else(|| SimError::Invariant {
                reason: format!(
                    "dao way '{way_id}' mods_pack row {row_idx} missing value in '{part}'"
                ),
            })?;
            let value = val_s.parse::<f64>().map_err(|_| SimError::Invariant {
                reason: format!(
                    "dao way '{way_id}' mods_pack row {row_idx} invalid value '{val_s}' in '{part}'"
                ),
            })?;
            if !value.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{way_id}' mods_pack row {row_idx} non-finite value '{val_s}'"
                    ),
                });
            }
            let w = match cols.next() {
                None | Some("") => None,
                Some(ws) => {
                    let parsed = ws.parse::<f64>().map_err(|_| SimError::Invariant {
                        reason: format!(
                            "dao way '{way_id}' mods_pack row {row_idx} invalid weight '{ws}' in '{part}'"
                        ),
                    })?;
                    if !parsed.is_finite() {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "dao way '{way_id}' mods_pack row {row_idx} non-finite weight '{ws}'"
                            ),
                        });
                    }
                    Some(parsed)
                }
            };
            let scope = cols
                .next()
                .map(|sc| {
                    sc.split(',')
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            if cols.next().is_some() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{way_id}' mods_pack row {row_idx} has unexpected extra ':' column in '{part}'"
                    ),
                });
            }
            row.push(ScopedModDef {
                stat: stat.to_owned(),
                value,
                w,
                scope,
            });
        }
        rows.push(row);
    }
    Ok(rows)
}

/// Decodes a one-letter Way node kind; unknown codes pass through unchanged.
fn dao_kind_name(code: &str) -> &str {
    match code {
        "S" => "start",
        "R" => "road",
        "s" => "small",
        "N" => "notable",
        "K" => "capstone",
        other => other,
    }
}

fn parse_opt_int<T: std::str::FromStr>(
    raw: Option<&str>,
    field: &str,
    way_id: &str,
    idx: usize,
) -> SimResult<Option<T>> {
    match raw {
        None | Some("") => Ok(None),
        Some(s) => s.parse::<T>().map(Some).map_err(|_| SimError::Invariant {
            reason: format!("dao way '{way_id}' node {idx} invalid {field} '{s}'"),
        }),
    }
}

pub(crate) fn parse_dao_nodes_pack(
    pack: &str,
    road_name: &str,
    facets: &[DaoFacetDef],
    way_id: &str,
) -> SimResult<Vec<DaoNodeDef>> {
    if pack.is_empty() {
        return Ok(Vec::new());
    }
    let mut nodes = Vec::new();
    for (idx, raw_line) in pack.split('\n').enumerate() {
        let line = raw_line.strip_suffix('\r').unwrap_or(raw_line);
        let local_id = u32::try_from(idx).map_err(|_| SimError::Invariant {
            reason: format!("dao way '{way_id}' nodes_pack index overflows u32: {idx}"),
        })?;
        let cols_all: Vec<&str> = line.split('\t').collect();
        if cols_all.len() > 9 {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao way '{way_id}' node {idx} has unexpected extra tab columns ({})",
                    cols_all.len()
                ),
            });
        }
        let head = cols_all.first().copied().unwrap_or("");
        let mut cols = head.split(',');
        let parse_coord = |raw: Option<&str>, axis: &str| -> SimResult<f32> {
            let s = raw.ok_or_else(|| SimError::Invariant {
                reason: format!("dao way '{way_id}' node {idx} missing {axis} coordinate"),
            })?;
            let val = s.parse::<f32>().map_err(|_| SimError::Invariant {
                reason: format!("dao way '{way_id}' node {idx} invalid {axis} coordinate '{s}'"),
            })?;
            if !val.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{way_id}' node {idx} non-finite {axis} coordinate '{s}'"
                    ),
                });
            }
            Ok(val)
        };
        let x = parse_coord(cols.next(), "x")?;
        let y = parse_coord(cols.next(), "y")?;
        let kind_raw = cols.next().unwrap_or("");
        if !matches!(kind_raw, "S" | "R" | "s" | "N" | "K") {
            return Err(SimError::Invariant {
                reason: format!("dao way '{way_id}' node {idx} invalid kind '{kind_raw}'"),
            });
        }
        let kind = kind_raw.to_owned();
        let kind_name = dao_kind_name(&kind).to_owned();
        let facet = parse_opt_int::<u8>(cols.next(), "facet", way_id, idx)?;
        let mod_row = parse_opt_int::<u16>(cols.next(), "mod_row", way_id, idx)?;
        if cols.next().is_some() {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao way '{way_id}' node {idx} header has unexpected extra ',' column"
                ),
            });
        }
        let default_label = match kind_name.as_str() {
            "road" => road_name,
            "small" => facet
                .and_then(|fi| facets.get(usize::from(fi)))
                .map_or("", |f| f.small_name.as_str()),
            _ => "",
        };
        let label = cols_all
            .get(1)
            .copied()
            .filter(|s| !s.is_empty())
            .unwrap_or(default_label)
            .to_owned();
        let opt_nonempty = |idx: usize| -> Option<String> {
            cols_all
                .get(idx)
                .copied()
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        };
        let split_csv = |s: &str| -> Vec<String> {
            s.split(',')
                .filter(|part| !part.is_empty())
                .map(str::to_owned)
                .collect()
        };
        let effect = opt_nonempty(2);
        let effect_tier = match opt_nonempty(3) {
            None => None,
            Some(tc) => {
                let mapped = match tc.as_str() {
                    "M" => "major",
                    "m" => "minor",
                    "K" => "keystone",
                    "E" => "enabler",
                    other => {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "dao way '{way_id}' node {idx} unknown effect_tier '{other}'"
                            ),
                        });
                    }
                };
                Some(mapped.to_owned())
            }
        };
        let raw_host_dao = cols_all.get(4).copied().map_or_else(Vec::new, split_csv);
        let host_dao = if effect.is_some() && raw_host_dao.is_empty() {
            vec![way_id.to_owned()]
        } else {
            raw_host_dao
        };
        let closes = opt_nonempty(5);
        let rivals = cols_all.get(6).copied().map_or_else(Vec::new, split_csv);
        let (closes_tags, requires_tags) = match cols_all.get(7).copied().filter(|s| !s.is_empty())
        {
            Some(tag_s) => {
                let mut parts = tag_s.splitn(2, '|');
                let ct = parts.next().map_or_else(Vec::new, split_csv);
                let rt = parts.next().map_or_else(Vec::new, split_csv);
                (ct, rt)
            }
            None => (Vec::new(), Vec::new()),
        };
        let art_id = opt_nonempty(8);
        nodes.push(DaoNodeDef {
            local_id,
            x,
            y,
            kind,
            kind_name,
            facet,
            mod_row,
            label,
            effect,
            effect_tier,
            host_dao,
            closes,
            rivals,
            closes_tags,
            requires_tags,
            art_id,
        });
    }
    Ok(nodes)
}

pub(crate) fn parse_dao_edges_pack(pack: &str, way_id: &str) -> SimResult<Vec<DaoDoEdge>> {
    if pack.is_empty() {
        return Ok(Vec::new());
    }
    let mut edges = Vec::new();
    for (src_idx, group) in pack.split(';').enumerate() {
        if group.is_empty() {
            continue;
        }
        let from = u32::try_from(src_idx).map_err(|_| SimError::Invariant {
            reason: format!("dao way '{way_id}' edges_pack source index overflows u32: {src_idx}"),
        })?;
        for tok in group.split(',') {
            let to = tok.parse::<u32>().map_err(|_| SimError::Invariant {
                reason: format!(
                    "dao way '{way_id}' edges_pack node {src_idx} has invalid edge token '{tok}'"
                ),
            })?;
            edges.push(DaoDoEdge { from, to });
        }
    }
    Ok(edges)
}
