//! Sparse binary encoder/decoder for `ItemRecord` (76 fields -> ~8 present on avg).

use sim_core::SimResult;
use sim_data::ItemRecord;
use sim_data::records_entities::{ItemAbilityEntry, ItemBonusEntry};

use crate::save::MAX_MSGPACK_DEPTH;
use crate::save_sparse_io::{Reader, Writer, corrupt};

macro_rules! item_fields {
    ($m:ident) => {
        $m! {
            0  id: req_str,
            1  owner_id: opt_str,
            2  kind: opt_tok,
            3  name: opt_str,
            4  name_en: opt_str,
            5  name_vi: opt_str,
            6  authored_scripted: opt_bool,
            7  name_key: opt_str,
            8  name_params: opt_val,
            9  element: opt_tok,
            10 elements: opt_val,
            11 base: opt_tok,
            12 template: opt_val,
            13 template_id: opt_str,
            14 tech_id: opt_str,
            15 tech_kind: opt_tok,
            16 diagram_id: opt_str,
            17 family_id: opt_str,
            18 species: opt_str,
            19 species_id: opt_str,
            20 maker_id: opt_str,
            21 consignor_id: opt_str,
            22 consigned_auction_id: opt_str,
            23 origin_market: opt_str,
            24 origin: opt_val,
            25 par_key: opt_str,
            26 plot: opt_val,
            27 tier: opt_i64,
            28 tier_name: opt_tok,
            29 tier_hint: opt_val,
            30 grade: opt_i64,
            31 quality: opt_val,
            32 rarity: opt_i64,
            33 realm_index: opt_i64,
            34 layers: opt_i64,
            35 qty: opt_f64,
            36 age: opt_f64,
            37 value: opt_f64,
            38 v_q0: opt_f64,
            39 attack: opt_f64,
            40 defense: opt_f64,
            41 capacity: opt_val,
            42 charges: opt_f64,
            43 max_charges: opt_f64,
            44 start_count: opt_i64,
            45 auction_bought_s: opt_i64,
            46 lost_since: opt_i64,
            47 sealed_l4_pts: opt_val,
            48 sealed_art_id: opt_str,
            49 sealed_element: opt_str,
            50 named: opt_str,
            51 unique: opt_bool,
            52 bound: opt_bool,
            53 consigned: opt_bool,
            54 lost: opt_bool,
            55 market_bought: opt_bool,
            56 reserved: opt_bool,
            57 shelf_protected: opt_bool,
            58 blind_auto_arm: opt_bool,
            59 adapted_copy: opt_bool,
            60 is_phu_bao: opt_bool,
            61 is_phu_bao_pattern: opt_bool,
            62 default_guard: opt_val,
            63 abilities: opt_abilities,
            64 affixes: opt_val,
            65 arts: opt_val,
            66 reserve_arts: opt_val,
            67 bonuses: opt_bonuses,
            68 effects: opt_val,
            69 modifiers: opt_val,
            70 names: opt_val,
            71 passives: opt_val,
            72 seal_clusters: opt_val,
            73 tags: opt_val,
            74 wards: opt_val,
            75 extras: ordmap_val,
        }
    };
}

macro_rules! count_item_field {
    ($c:expr, $it:expr, $field:ident, req_str) => {
        if !$it.$field.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_str) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_tok) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_i64) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_f64) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_bool) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_val) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_abilities) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, opt_bonuses) => {
        if $it.$field.is_some() {
            $c += 1;
        }
    };
    ($c:expr, $it:expr, $field:ident, ordmap_val) => {
        if !$it.$field.is_empty() {
            $c += 1;
        }
    };
}

macro_rules! write_item_field {
    ($w:expr, $it:expr, $idx:expr, $field:ident, req_str) => {
        if !$it.$field.is_empty() {
            $w.push($idx);
            $w.put_str(&$it.$field);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_str) => {
        if let Some(v) = &$it.$field {
            $w.push($idx);
            $w.put_str(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_tok) => {
        if let Some(v) = &$it.$field {
            $w.push($idx);
            $w.put_key(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_i64) => {
        if let Some(v) = $it.$field {
            $w.push($idx);
            $w.put_zigzag(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_f64) => {
        if let Some(v) = $it.$field {
            $w.push($idx);
            $w.put_f64(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_bool) => {
        if let Some(v) = $it.$field {
            $w.push($idx);
            $w.put_bool(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_val) => {
        if let Some(v) = &$it.$field {
            $w.push($idx);
            $w.put_val(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_abilities) => {
        if let Some(v) = &$it.$field {
            $w.push($idx);
            $w.put_abilities(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, opt_bonuses) => {
        if let Some(v) = &$it.$field {
            $w.push($idx);
            $w.put_bonuses(v);
        }
    };
    ($w:expr, $it:expr, $idx:expr, $field:ident, ordmap_val) => {
        if !$it.$field.is_empty() {
            $w.push($idx);
            $w.put_ordmap_val(&$it.$field);
        }
    };
}

macro_rules! read_item_field {
    ($r:expr, $it:expr, $field:ident, req_str) => {
        $it.$field = $r.str()?;
    };
    ($r:expr, $it:expr, $field:ident, opt_str) => {
        $it.$field = Some($r.str()?);
    };
    ($r:expr, $it:expr, $field:ident, opt_tok) => {
        $it.$field = Some($r.key()?);
    };
    ($r:expr, $it:expr, $field:ident, opt_i64) => {
        $it.$field = Some($r.i64()?);
    };
    ($r:expr, $it:expr, $field:ident, opt_f64) => {
        $it.$field = Some($r.f64()?);
    };
    ($r:expr, $it:expr, $field:ident, opt_bool) => {
        $it.$field = Some($r.bool()?);
    };
    ($r:expr, $it:expr, $field:ident, opt_val) => {
        $it.$field = Some($r.val(MAX_MSGPACK_DEPTH)?);
    };
    ($r:expr, $it:expr, $field:ident, opt_abilities) => {
        let v: Vec<ItemAbilityEntry> = $r.abilities()?;
        $it.$field = Some(v);
    };
    ($r:expr, $it:expr, $field:ident, opt_bonuses) => {
        let v: Vec<ItemBonusEntry> = $r.bonuses()?;
        $it.$field = Some(v);
    };
    ($r:expr, $it:expr, $field:ident, ordmap_val) => {
        $it.$field = $r.ordmap_val()?;
    };
}

pub(crate) fn write_item(w: &mut Writer<'_>, it: &ItemRecord) {
    let mut cnt = 0_u8;
    macro_rules! do_count {
        ($($idx:literal $field:ident : $kind:ident,)*) => {
            $(count_item_field!(cnt, it, $field, $kind);)*
        };
    }
    item_fields!(do_count);
    w.push(cnt);
    macro_rules! do_write {
        ($($idx:literal $field:ident : $kind:ident,)*) => {
            $(write_item_field!(w, it, $idx, $field, $kind);)*
        };
    }
    item_fields!(do_write);
}

pub(crate) fn read_item(r: &mut Reader<'_>) -> SimResult<ItemRecord> {
    const N_FIELDS: usize = 76;
    const { assert!(N_FIELDS <= 128) };
    let cnt = usize::from(r.u8()?);
    if cnt > N_FIELDS {
        return Err(corrupt("ItemRecord field count out of bounds"));
    }
    let mut seen = [0_u64; 2];
    let mut it = ItemRecord::default();
    for _ in 0..cnt {
        let idx = r.u8()?;
        let i = usize::from(idx);
        if i >= N_FIELDS {
            return Err(corrupt("unknown ItemRecord field index"));
        }
        let Some(word) = seen.get_mut(i >> 6) else {
            return Err(corrupt("unknown ItemRecord field index"));
        };
        let bit = 1_u64 << (i & 63);
        if (*word & bit) != 0 {
            return Err(corrupt("duplicate ItemRecord field index"));
        }
        *word |= bit;
        macro_rules! do_read {
            ($($fidx:literal $field:ident : $kind:ident,)*) => {
                match idx {
                    $($fidx => { read_item_field!(r, it, $field, $kind); })*
                    _ => return Err(corrupt("unknown ItemRecord field index")),
                }
            };
        }
        item_fields!(do_read);
    }
    Ok(it)
}
