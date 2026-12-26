//! Sparse binary encoder/decoder for `places`, `provinces`, `events`, `ties`, `ratings`, and `world`.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};
use sim_data::records_world::{
    HerbGroundEntry, HerbSiteRecord, PlaceLinkEntry, PlaceLocalRecord, ProvinceNeighbourEntry,
    ProvincePassEntry, RatingSeedsRecord, WorldNamedRecords,
};
use sim_data::{EventRecord, PlaceRecord, ProvinceRecord, RatingRecord, TieRecord};
use sim_state::{RatingBatchState, RatingPanelRecord, RatingPanelResult};

use crate::save::MAX_MSGPACK_DEPTH;
use crate::save_sparse_io::{Reader, Writer, corrupt, safe_cap};

const MAX_PREALLOC_CAP: usize = 4_096;
const MAX_PANELS_PREALLOC: usize = 65_536;
const MAX_PAIRS_PREALLOC: usize = 262_144;

fn put_ordmap_f64(w: &mut Writer<'_>, m: &OrdMap<String, f64>) {
    w.put_usize(m.len());
    for (k, &v) in m.iter() {
        w.put_key(k);
        w.put_f64(v);
    }
}
fn read_ordmap_f64(r: &mut Reader<'_>) -> SimResult<OrdMap<String, f64>> {
    let n = r.len()?;
    let mut out = OrdMap::with_capacity(safe_cap(n, 9, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        let k = r.key()?;
        let v = r.f64()?;
        if out.insert(k, v).is_some() {
            return Err(corrupt("duplicate map key"));
        }
    }
    Ok(out)
}
fn put_ordmap_i64(w: &mut Writer<'_>, m: &OrdMap<String, i64>) {
    w.put_usize(m.len());
    for (k, &v) in m.iter() {
        w.put_key(k);
        w.put_zigzag(v);
    }
}
fn read_ordmap_i64(r: &mut Reader<'_>) -> SimResult<OrdMap<String, i64>> {
    let n = r.len()?;
    let mut out = OrdMap::with_capacity(safe_cap(n, 2, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        let k = r.key()?;
        let v = r.i64()?;
        if out.insert(k, v).is_some() {
            return Err(corrupt("duplicate map key"));
        }
    }
    Ok(out)
}
fn put_vec_f64(w: &mut Writer<'_>, v: &[f64]) {
    w.put_usize(v.len());
    for &x in v {
        w.put_f64(x);
    }
}
fn read_vec_f64(r: &mut Reader<'_>) -> SimResult<Vec<f64>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 8, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        out.push(r.f64()?);
    }
    Ok(out)
}
fn put_herb_grounds(w: &mut Writer<'_>, v: &[HerbGroundEntry]) {
    w.put_usize(v.len());
    for h in v {
        w.put_key(&h.herb);
        w.put_f64(h.fit);
    }
}
fn read_herb_grounds(r: &mut Reader<'_>) -> SimResult<Vec<HerbGroundEntry>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 9, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        out.push(HerbGroundEntry {
            herb: r.key()?,
            fit: r.f64()?,
        });
    }
    Ok(out)
}
fn put_herb_site(w: &mut Writer<'_>, h: &HerbSiteRecord) {
    w.put_key(&h.resource);
    w.put_key(&h.kind);
    w.put_key(&h.grade);
    w.put_f64(h.base_output);
    w.put_f64(h.reserve_max);
    w.put_f64(h.reserve);
    w.put_bool(h.worked);
    w.put_f64(h.last_output);
    match &h.main_herb {
        None => w.put_bool(false),
        Some(s) => {
            w.put_bool(true);
            w.put_key(s);
        }
    }
    put_ordmap_f64(w, &h.by_good);
}
fn read_herb_site(r: &mut Reader<'_>) -> SimResult<HerbSiteRecord> {
    Ok(HerbSiteRecord {
        resource: r.key()?,
        kind: r.key()?,
        grade: r.key()?,
        base_output: r.f64()?,
        reserve_max: r.f64()?,
        reserve: r.f64()?,
        worked: r.bool()?,
        last_output: r.f64()?,
        main_herb: if r.bool()? { Some(r.key()?) } else { None },
        by_good: read_ordmap_f64(r)?,
    })
}
fn put_place_local(w: &mut Writer<'_>, l: &PlaceLocalRecord) {
    let mut m = 0_u8;
    if l.pop.is_some() {
        m |= 1;
    }
    if l.pop0.is_some() {
        m |= 2;
    }
    if l.s_top.is_some() {
        m |= 4;
    }
    if l.ore.is_some() {
        m |= 8;
    }
    if l.last_ore.is_some() {
        m |= 16;
    }
    if !l.herbs.is_empty() {
        m |= 32;
    }
    if !l.last_herbs.is_empty() {
        m |= 64;
    }
    w.push(m);
    if let Some(v) = l.pop {
        w.put_f64(v);
    }
    if let Some(v) = l.pop0 {
        w.put_f64(v);
    }
    if let Some(v) = l.s_top {
        w.put_f64(v);
    }
    if let Some(s) = &l.ore {
        w.put_str(s);
    }
    if let Some(v) = l.last_ore {
        w.put_f64(v);
    }
    if (m & 32) != 0 {
        put_herb_grounds(w, &l.herbs);
    }
    if (m & 64) != 0 {
        put_ordmap_i64(w, &l.last_herbs);
    }
}
fn read_place_local(r: &mut Reader<'_>) -> SimResult<PlaceLocalRecord> {
    let m = r.u8()?;
    if (m & !0x7f) != 0 {
        return Err(corrupt("unknown place_local bitmask flags"));
    }
    Ok(PlaceLocalRecord {
        pop: if (m & 1) != 0 { Some(r.f64()?) } else { None },
        pop0: if (m & 2) != 0 { Some(r.f64()?) } else { None },
        s_top: if (m & 4) != 0 { Some(r.f64()?) } else { None },
        ore: if (m & 8) != 0 { Some(r.str()?) } else { None },
        last_ore: if (m & 16) != 0 { Some(r.f64()?) } else { None },
        herbs: if (m & 32) != 0 {
            read_herb_grounds(r)?
        } else {
            Vec::new()
        },
        last_herbs: if (m & 64) != 0 {
            read_ordmap_i64(r)?
        } else {
            OrdMap::new()
        },
    })
}
fn put_place_links(w: &mut Writer<'_>, v: &[PlaceLinkEntry]) {
    w.put_usize(v.len());
    for l in v {
        w.put_str(&l.to);
        w.put_f64(l.seasons);
        w.put_key(&l.kind);
        w.put_f64(l.km);
    }
}
fn read_place_links(r: &mut Reader<'_>) -> SimResult<Vec<PlaceLinkEntry>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 18, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        out.push(PlaceLinkEntry {
            to: r.str()?,
            seasons: r.f64()?,
            kind: r.key()?,
            km: r.f64()?,
        });
    }
    Ok(out)
}
fn put_prov_neigh(w: &mut Writer<'_>, v: &[ProvinceNeighbourEntry]) {
    w.put_usize(v.len());
    for x in v {
        w.put_str(&x.province);
        w.put_zigzag(x.border);
    }
}
fn read_prov_neigh(r: &mut Reader<'_>) -> SimResult<Vec<ProvinceNeighbourEntry>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 2, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        out.push(ProvinceNeighbourEntry {
            province: r.str()?,
            border: r.i64()?,
        });
    }
    Ok(out)
}
fn put_prov_pass(w: &mut Writer<'_>, v: &[ProvincePassEntry]) {
    w.put_usize(v.len());
    for x in v {
        w.put_str(&x.province);
        w.put_f64(x.share);
    }
}
fn read_prov_pass(r: &mut Reader<'_>) -> SimResult<Vec<ProvincePassEntry>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 9, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        out.push(ProvincePassEntry {
            province: r.str()?,
            share: r.f64()?,
        });
    }
    Ok(out)
}

macro_rules! count_wf {
    ($c:expr, $x:expr, $f:ident, req_str) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, req_i64) => {
        if $x.$f != 0 {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, vec_str) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, vec_val) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, ordmap_val) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, place_links) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, prov_neigh) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, prov_pass) => {
        if !$x.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $x:expr, $f:ident, $other:ident) => {
        if $x.$f.is_some() {
            $c += 1;
        }
    };
}
macro_rules! write_wf {
    ($w:expr, $x:expr, $i:expr, $f:ident, req_str) => { if !$x.$f.is_empty() { $w.push($i); $w.put_str(&$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, req_i64) => { if $x.$f != 0 { $w.push($i); $w.put_zigzag($x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_str) => { if let Some(v) = &$x.$f { $w.push($i); $w.put_str(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_i64) => { if let Some(v) = $x.$f { $w.push($i); $w.put_zigzag(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_f64) => { if let Some(v) = $x.$f { $w.push($i); $w.put_f64(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_bool) => { if let Some(v) = $x.$f { $w.push($i); $w.put_bool(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_val) => { if let Some(v) = &$x.$f { $w.push($i); $w.put_val(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, vec_str) => { if !$x.$f.is_empty() { $w.push($i); $w.put_vec_str(&$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, vec_val) => { if !$x.$f.is_empty() { $w.push($i); $w.put_vec_val(&$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_vec_str) => { if let Some(v) = &$x.$f { $w.push($i); $w.put_vec_str(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_vec_val) => { if let Some(v) = &$x.$f { $w.push($i); $w.put_vec_val(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_vec_f64) => { if let Some(v) = &$x.$f { $w.push($i); put_vec_f64($w, v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, ordmap_val) => { if !$x.$f.is_empty() { $w.push($i); $w.put_ordmap_val(&$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_ordmap_val) => { if let Some(v) = &$x.$f { $w.push($i); $w.put_ordmap_val(v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_ordmap_f64) => { if let Some(v) = &$x.$f { $w.push($i); put_ordmap_f64($w, v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_herb_grounds) => { if let Some(v) = &$x.$f { $w.push($i); put_herb_grounds($w, v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_herb_site) => { if let Some(v) = &$x.$f { $w.push($i); put_herb_site($w, v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_place_local) => { if let Some(v) = &$x.$f { $w.push($i); put_place_local($w, v); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, place_links) => { if !$x.$f.is_empty() { $w.push($i); put_place_links($w, &$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, prov_neigh) => { if !$x.$f.is_empty() { $w.push($i); put_prov_neigh($w, &$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, prov_pass) => { if !$x.$f.is_empty() { $w.push($i); put_prov_pass($w, &$x.$f); } };
    ($w:expr, $x:expr, $i:expr, $f:ident, opt_rating_seeds) => {
        if let Some(s) = &$x.$f { $w.push($i); $w.put_zigzag(s.season); put_ordmap_i64($w, &s.counts); }
    };
}
macro_rules! read_wf {
    ($r:expr, $x:expr, $f:ident, req_str) => {
        $x.$f = $r.str()?;
    };
    ($r:expr, $x:expr, $f:ident, req_i64) => {
        $x.$f = $r.i64()?;
    };
    ($r:expr, $x:expr, $f:ident, opt_str) => {
        $x.$f = Some($r.str()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_i64) => {
        $x.$f = Some($r.i64()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_f64) => {
        $x.$f = Some($r.f64()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_bool) => {
        $x.$f = Some($r.bool()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_val) => {
        $x.$f = Some($r.val(MAX_MSGPACK_DEPTH)?);
    };
    ($r:expr, $x:expr, $f:ident, vec_str) => {
        $x.$f = $r.vec_str()?;
    };
    ($r:expr, $x:expr, $f:ident, vec_val) => {
        $x.$f = $r.vec_val()?;
    };
    ($r:expr, $x:expr, $f:ident, opt_vec_str) => {
        $x.$f = Some($r.vec_str()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_vec_val) => {
        $x.$f = Some($r.vec_val()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_vec_f64) => {
        $x.$f = Some(read_vec_f64($r)?);
    };
    ($r:expr, $x:expr, $f:ident, ordmap_val) => {
        $x.$f = $r.ordmap_val()?;
    };
    ($r:expr, $x:expr, $f:ident, opt_ordmap_val) => {
        $x.$f = Some($r.ordmap_val()?);
    };
    ($r:expr, $x:expr, $f:ident, opt_ordmap_f64) => {
        $x.$f = Some(read_ordmap_f64($r)?);
    };
    ($r:expr, $x:expr, $f:ident, opt_herb_grounds) => {
        $x.$f = Some(read_herb_grounds($r)?);
    };
    ($r:expr, $x:expr, $f:ident, opt_herb_site) => {
        $x.$f = Some(read_herb_site($r)?);
    };
    ($r:expr, $x:expr, $f:ident, opt_place_local) => {
        $x.$f = Some(read_place_local($r)?);
    };
    ($r:expr, $x:expr, $f:ident, place_links) => {
        $x.$f = read_place_links($r)?;
    };
    ($r:expr, $x:expr, $f:ident, prov_neigh) => {
        $x.$f = read_prov_neigh($r)?;
    };
    ($r:expr, $x:expr, $f:ident, prov_pass) => {
        $x.$f = read_prov_pass($r)?;
    };
    ($r:expr, $x:expr, $f:ident, opt_rating_seeds) => {
        $x.$f = Some(RatingSeedsRecord {
            season: $r.i64()?,
            counts: read_ordmap_i64($r)?,
        });
    };
}

macro_rules! impl_sparse_rec {
    ($wfn:ident, $rfn:ident, $ty:ty, $label:literal, { $($idx:literal $f:ident : $k:ident,)* }) => {
        pub(crate) fn $wfn(w: &mut Writer<'_>, x: &$ty) {
            let mut cnt = 0_u8;
            $(count_wf!(cnt, x, $f, $k);)*
            w.push(cnt);
            $(write_wf!(w, x, $idx, $f, $k);)*
        }
        pub(crate) fn $rfn(r: &mut Reader<'_>) -> SimResult<$ty> {
            const N_FIELDS: usize = [$(stringify!($f)),*].len();
            const { assert!(N_FIELDS <= 64) };
            let cnt = usize::from(r.u8()?);
            if cnt > N_FIELDS {
                return Err(corrupt(concat!($label, " field count out of bounds")));
            }
            let mut seen = 0_u64;
            let mut x = <$ty>::default();
            for _ in 0..cnt {
                let idx = r.u8()?;
                let i = usize::from(idx);
                if i >= N_FIELDS {
                    return Err(corrupt(concat!("unknown ", $label, " field index")));
                }
                let bit = 1_u64 << i;
                if (seen & bit) != 0 {
                    return Err(corrupt(concat!("duplicate ", $label, " field index")));
                }
                seen |= bit;
                match idx {
                    $($idx => { read_wf!(r, x, $f, $k); })*
                    _ => return Err(corrupt(concat!("unknown ", $label, " field index"))),
                }
            }
            Ok(x)
        }
    };
}

impl_sparse_rec!(write_place, read_place, PlaceRecord, "PlaceRecord", {
    0 id: req_str, 1 name: req_str, 2 name_han: opt_str, 3 former_name: opt_str, 4 gloss: opt_str,
    5 place_type: opt_str, 6 kind: opt_str, 7 region_id: opt_str, 8 province_id: opt_str,
    9 province: opt_val, 10 continent_id: opt_i64, 11 sect_id: opt_str, 12 hall_of: opt_val,
    13 holder: opt_val, 14 owner_key: opt_val, 15 tile: opt_val, 16 density: opt_f64,
    17 danger: opt_f64, 18 qi: opt_val, 19 livability: opt_f64, 20 rain_mm: opt_f64,
    21 temp_c: opt_f64, 22 river: opt_val, 23 coast: opt_val, 24 port: opt_val, 25 open: opt_val,
    26 market: opt_bool, 27 bounties: opt_bool, 28 famous: opt_bool, 29 famous_site_key: opt_str,
    30 hidden: opt_bool, 31 hidden_h: opt_val, 32 hidden_slot_id: opt_val, 33 no_site: opt_bool,
    34 lived: opt_vec_f64, 35 former: opt_val, 36 site: opt_val, 37 site_grade: opt_val,
    38 site_kind: opt_val, 39 slot: opt_val, 40 v2_slot: opt_val, 41 territory: opt_val,
    42 array: opt_val, 43 herb_grounds: opt_herb_grounds, 44 herb_site: opt_herb_site,
    45 resource: opt_val, 46 local: opt_place_local, 47 lore: opt_val, 48 note: opt_val,
    49 cycle: opt_val, 50 founded: opt_val, 51 origin_event: opt_val, 52 seat_moved: opt_val,
    53 shelf_season: opt_i64, 54 showcase_year: opt_i64, 55 stock_year: opt_i64,
    56 links: place_links, 57 scars: opt_vec_val, 58 extras: ordmap_val,
});

impl_sparse_rec!(write_province, read_province, ProvinceRecord, "ProvinceRecord", {
    0 id: req_str, 1 key: req_str, 2 name: req_str, 3 region_id: req_str, 4 kind: opt_str,
    5 seat_kind: opt_str, 6 seat_place: opt_str, 7 places: vec_str, 8 neighbours: prov_neigh,
    9 pass_to: prov_pass, 10 population: opt_f64, 11 capacity: opt_f64, 12 infra: opt_f64,
    13 infra_old: opt_f64, 14 access: opt_f64, 15 dist: opt_val, 16 coast: opt_val,
    17 river_tiles: opt_i64, 18 road_tiles: opt_i64, 19 slots: opt_val, 20 buildings: opt_val,
    21 next_building: opt_val, 22 main_good: opt_val, 23 secondary_goods: opt_vec_str,
    24 goods_fixed: opt_val, 25 usage: opt_val, 26 states: opt_val, 27 modifiers: opt_val,
    28 own_value: opt_val, 29 potential: opt_ordmap_f64, 30 production_class: opt_ordmap_f64,
    31 production_total: opt_f64, 32 production_value: opt_val, 33 p0: opt_val, 34 extras: ordmap_val,
});

impl_sparse_rec!(write_event, read_event, EventRecord, "EventRecord", {
    0 id: req_str, 1 year: req_i64, 2 season: req_i64, 3 event_type: opt_str, 4 kind: opt_str,
    5 text: req_str, 6 text_key: opt_str, 7 text_params: opt_ordmap_val, 8 news: opt_bool,
    9 item: opt_val, 10 items: vec_val, 11 people: vec_val, 12 place: opt_val,
    13 from_place: opt_val, 14 places: vec_val, 15 data: opt_val, 16 extras: ordmap_val,
});

impl_sparse_rec!(write_tie, read_tie, TieRecord, "TieRecord", {
    0 id: req_str, 1 a: req_str, 2 b: req_str, 3 pin: opt_val, 4 feud: opt_val,
    5 soft: opt_val, 6 debt: opt_val, 7 favour: opt_val, 8 outside_cap: opt_val, 9 extras: ordmap_val,
});

impl_sparse_rec!(write_rating, read_rating, RatingRecord, "RatingRecord", {
    0 id: req_str, 1 base: opt_f64, 2 offset: opt_f64, 3 n: opt_i64, 4 state: opt_str,
    5 realm: opt_i64, 6 prev: opt_f64, 7 prev_realm: opt_i64, 8 sig: opt_str, 9 version: opt_str,
    10 panels: opt_i64, 11 seeds: opt_rating_seeds, 12 kd_ids: opt_vec_str, 13 kd_year: opt_val,
    14 extras: ordmap_val,
});

fn put_opt_ordmap_val(w: &mut Writer<'_>, m: &Option<OrdMap<String, Value>>) {
    match m {
        None => w.put_bool(false),
        Some(v) => {
            w.put_bool(true);
            w.put_ordmap_val(v);
        }
    }
}
fn read_opt_ordmap_val(r: &mut Reader<'_>) -> SimResult<Option<OrdMap<String, Value>>> {
    Ok(if r.bool()? {
        Some(r.ordmap_val()?)
    } else {
        None
    })
}

pub(crate) fn write_world_named(w: &mut Writer<'_>, wn: &WorldNamedRecords) {
    put_opt_ordmap_val(w, &wn.w_clock);
    put_opt_ordmap_val(w, &wn.w_meta);
    put_opt_ordmap_val(w, &wn.w_wars);
    put_opt_ordmap_val(w, &wn.w_npc_arcs);
    put_opt_ordmap_val(w, &wn.w_tie_queue);
    put_opt_ordmap_val(w, &wn.w_tie_rows);
    put_opt_ordmap_val(w, &wn.w_cast_life);
    put_opt_ordmap_val(w, &wn.w_abode_npcs);
    put_opt_ordmap_val(w, &wn.w_observer_state);
    put_opt_ordmap_val(w, &wn.w_storyteller_rules);
    put_opt_ordmap_val(w, &wn.w_talent);
    put_opt_ordmap_val(w, &wn.w_world_ledgers);
    put_opt_ordmap_val(w, &wn.w_scripted_events);
    w.put_usize(wn.extras.len());
    for (k, v) in wn.extras.iter() {
        w.put_str(k);
        w.put_ordmap_val(v);
    }
}

pub(crate) fn read_world_named(r: &mut Reader<'_>) -> SimResult<WorldNamedRecords> {
    let w_clock = read_opt_ordmap_val(r)?;
    let w_meta = read_opt_ordmap_val(r)?;
    let w_wars = read_opt_ordmap_val(r)?;
    let w_npc_arcs = read_opt_ordmap_val(r)?;
    let w_tie_queue = read_opt_ordmap_val(r)?;
    let w_tie_rows = read_opt_ordmap_val(r)?;
    let w_cast_life = read_opt_ordmap_val(r)?;
    let w_abode_npcs = read_opt_ordmap_val(r)?;
    let w_observer_state = read_opt_ordmap_val(r)?;
    let w_storyteller_rules = read_opt_ordmap_val(r)?;
    let w_talent = read_opt_ordmap_val(r)?;
    let w_world_ledgers = read_opt_ordmap_val(r)?;
    let w_scripted_events = read_opt_ordmap_val(r)?;
    let n = r.len()?;
    let mut extras = OrdMap::with_capacity(safe_cap(n, 2, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        let k = r.str()?;
        let v = r.ordmap_val()?;
        if extras.insert(k, v).is_some() {
            return Err(corrupt("duplicate map key"));
        }
    }
    Ok(WorldNamedRecords {
        w_clock,
        w_meta,
        w_wars,
        w_npc_arcs,
        w_tie_queue,
        w_tie_rows,
        w_cast_life,
        w_abode_npcs,
        w_observer_state,
        w_storyteller_rules,
        w_talent,
        w_world_ledgers,
        w_scripted_events,
        extras,
    })
}

pub(crate) fn write_rating_batch(w: &mut Writer<'_>, b: &RatingBatchState) {
    w.put_str(&b.game_seed);
    w.put_zigzag(b.season);
    w.put_zigzag(b.budget);
    w.put_zigzag(b.panel_budget);
    w.put_zigzag(b.waiting);
    w.put_zigzag(b.panel_fights);
    w.put_zigzag(b.pair_fights);
    w.put_zigzag(b.mirror_fights);
    w.put_usize(b.panels.len());
    for p in &b.panels {
        w.put_str(&p.id);
        w.put_zigzag(p.realm);
        w.put_bool(p.coarse);
        w.put_bool(p.warm);
        w.put_zigzag(p.start_k);
        w.put_str(&p.sig);
        w.put_zigzag(p.panels_before);
        put_ordmap_i64(w, &p.counts);
        let rm = u8::from(p.result.base.is_some())
            | (u8::from(p.result.fights.is_some()) << 1)
            | (u8::from(!p.result.probes.is_empty()) << 2)
            | (u8::from(p.max_fights != 0) << 3);
        w.push(rm);
        if let Some(v) = p.result.base {
            w.put_f64(v);
        }
        if let Some(v) = p.result.fights {
            w.put_zigzag(v);
        }
        if !p.result.probes.is_empty() {
            w.put_usize(p.result.probes.len());
            for &(k, f, s) in &p.result.probes {
                w.put_zigzag(k);
                w.put_zigzag(f);
                w.put_f64(s);
            }
        }
        if (rm & 8) != 0 {
            w.put_zigzag(p.max_fights);
        }
    }
    w.put_usize(b.pairs.len());
    for (a, b_id, side, kind, score, seed) in &b.pairs {
        w.put_str(a);
        w.put_str(b_id);
        w.put_zigzag(*side);
        w.put_key(kind);
        w.put_f64(*score);
        w.put_str(seed);
    }
    w.put_vec_val(&b.mirrors);
}

pub(crate) fn read_rating_batch(r: &mut Reader<'_>) -> SimResult<RatingBatchState> {
    let game_seed = r.str()?;
    let season = r.i64()?;
    let budget = r.i64()?;
    let panel_budget = r.i64()?;
    let waiting = r.i64()?;
    let panel_fights = r.i64()?;
    let pair_fights = r.i64()?;
    let mirror_fights = r.i64()?;
    let panels_len = r.len()?;
    let mut panels =
        Vec::with_capacity(safe_cap(panels_len, 9, r.remaining(), MAX_PANELS_PREALLOC));
    for _ in 0..panels_len {
        let id = r.str()?;
        let realm = r.i64()?;
        let coarse = r.bool()?;
        let warm = r.bool()?;
        let start_k = r.i64()?;
        let sig = r.str()?;
        let panels_before = r.i64()?;
        let counts = read_ordmap_i64(r)?;
        let rm = r.u8()?;
        if (rm & !0x0F) != 0 {
            return Err(corrupt("unknown rating_batch bitmask flags"));
        }
        let base = if (rm & 1) != 0 { Some(r.f64()?) } else { None };
        let fights = if (rm & 2) != 0 { Some(r.i64()?) } else { None };
        let probes = if (rm & 4) != 0 {
            let n = r.len()?;
            let mut pv = Vec::with_capacity(safe_cap(n, 10, r.remaining(), MAX_PREALLOC_CAP));
            for _ in 0..n {
                pv.push((r.i64()?, r.i64()?, r.f64()?));
            }
            pv
        } else {
            Vec::new()
        };
        let max_fights = if (rm & 8) != 0 { r.i64()? } else { 0 };
        panels.push(RatingPanelRecord {
            id,
            realm,
            coarse,
            warm,
            start_k,
            sig,
            panels_before,
            counts,
            result: RatingPanelResult {
                base,
                probes,
                fights,
            },
            max_fights,
        });
    }
    let pairs_len = r.len()?;
    let mut pairs = Vec::with_capacity(safe_cap(pairs_len, 13, r.remaining(), MAX_PAIRS_PREALLOC));
    for _ in 0..pairs_len {
        pairs.push((r.str()?, r.str()?, r.i64()?, r.key()?, r.f64()?, r.str()?));
    }
    let mirrors = r.vec_val()?;
    Ok(RatingBatchState {
        game_seed,
        season,
        budget,
        panel_budget,
        waiting,
        panel_fights,
        pair_fights,
        mirror_fights,
        panels,
        pairs,
        mirrors,
    })
}
