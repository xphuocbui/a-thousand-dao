//! Sparse binary encoder/decoder for `PersonRecord` (168 fields -> ~37 present on avg).

use std::sync::Arc;

use sim_core::{OrdMap, SimResult};
use sim_data::PersonRecord;
use sim_data::records_entities::{
    BtFateRecord, CopingTraitRecord, DiagramSlotRecord, GainedTraitRecord, NpcTraitsRecord,
    PersonBondRecord, PersonDiagramRecord, PersonTechDefRecord, SkillEntryRecord,
    TalentTraitRecord, ThienPhuRecord, TieRowRecord,
};

use crate::save::MAX_MSGPACK_DEPTH;
use crate::save_sparse_io::{Reader, Writer, corrupt, read_techniques};

macro_rules! person_fields {
    ($m:ident) => {
        $m! {
            0   id: req_str,
            1   name: req_str,
            2   nickname: opt_str,
            3   gender: opt_str,
            4   alive: req_bool,
            5   is_player: req_bool,
            6   is_beast: req_bool,
            7   age: req_f64,
            8   aged_old: req_bool,
            9   born_year: opt_i64,
            10  death_year: opt_i64,
            11  death_cause: opt_str,
            12  created_by: opt_str,
            13  visual_age_band: opt_str,
            14  origin: opt_str,
            15  archetype: opt_str,
            16  birth_mode: opt_str,
            17  role: opt_str,
            18  species: opt_str,
            19  portrait_path: opt_str,
            20  cast_key: opt_str,
            21  authored_rank: opt_str,
            22  build_source: opt_str,
            23  background: opt_val,
            24  canonical_dao: opt_str,
            25  scripted_dao: opt_val,
            26  dao_facet: opt_str,
            27  dao_lineage_id: opt_str,
            28  su_mon_lineage_id: opt_str,
            29  sect_id: opt_str,
            30  sect_rank: opt_str,
            31  last_sect_id: opt_str,
            32  last_sect_rank: opt_str,
            33  ever_joined_sect: opt_bool,
            34  joined_season: opt_i64,
            35  joined_year: opt_i64,
            36  clan_id: opt_str,
            37  family_id: opt_str,
            38  location_id: opt_str,
            39  home_id: opt_str,
            40  birthplace: opt_str,
            41  owner_id: opt_str,
            42  parent_id: opt_str,
            43  co_parent_id: opt_str,
            44  master_id: opt_str,
            45  spouse_id: opt_str,
            46  marital_status: opt_str,
            47  romance_open: opt_bool,
            48  late_spouse: opt_val,
            49  late_dao_lu: opt_val,
            50  past_spouses: vec_val,
            51  past_su_do: vec_val,
            52  served_under: opt_str,
            53  realm_index: req_i64,
            54  stage: req_i64,
            55  level: req_i64,
            56  level_peak: req_i64,
            57  tu_vi: req_f64,
            58  root: opt_val,
            59  linh_can: opt_val,
            60  thien_phu: opt_thien_phu,
            61  power: opt_f64,
            62  vitality: req_f64,
            63  dan_doc: req_f64,
            64  tam_ma: req_f64,
            65  lifespan_bonus: req_f64,
            66  loyalty: opt_f64,
            67  bond: opt_bond,
            68  bond_years: opt_f64,
            69  attitude: opt_val,
            70  prov: opt_f64,
            71  stone_boost: opt_f64,
            72  has_insight: opt_bool,
            73  advance_insight_pp: opt_f64,
            74  has_edge: opt_bool,
            75  bt_fate: opt_bt_fate,
            76  bare_attempts: req_i64,
            77  failed_pills: req_i64,
            78  heart_demon_used: opt_val,
            79  talisman_used: opt_bool,
            80  hoa_than_root_tier: opt_i64,
            81  sun_dao_tam_realm_gained: opt_val,
            82  season_time_used: opt_f64,
            83  injured_seasons: opt_i64,
            84  injured_this_season: opt_bool,
            85  hatched: opt_bool,
            86  hatched_this_season: opt_bool,
            87  active_in_combat: opt_bool,
            88  is_natal: opt_bool,
            89  natal_item_id: opt_str,
            90  natal_anchor_season: opt_i64,
            91  natal_base_seasons: opt_i64,
            92  natal_paused: opt_bool,
            93  natal_seasons: opt_f64,
            94  sealing_exhaustion_seasons: req_i64,
            95  sealing_job: opt_val,
            96  abode_grade: opt_i64,
            97  abode_slot: opt_val,
            98  abode_unpaid: opt_i64,
            99  last_feud_year: opt_i64,
            100 last_talk_season: opt_i64,
            101 last_trait_shift_season: opt_i64,
            102 blink_year: opt_i64,
            103 met_player: opt_bool,
            104 visited: opt_val,
            105 cast_compacted: opt_bool,
            106 compacted: opt_bool,
            107 has_ledger_or_biography_milestone: opt_bool,
            108 tree_baseline: opt_str,
            109 tree_points: opt_i64,
            110 quest_tree_points_used: opt_i64,
            111 quest_gain_total_w: opt_f64,
            112 way_glimpses_used: opt_val,
            113 gp_st_raw_used: opt_val,
            114 gp_st_season: opt_i64,
            115 estate_at_death: opt_val,
            116 main_tech: opt_str,
            117 second_tech: opt_str,
            118 aux_tech: vec_str,
            119 combat: opt_val,
            120 diagram: opt_diagram,
            121 diagram_preset_foreseen: opt_diagram,
            122 diagram_preset_ambush: opt_diagram,
            123 equipped: opt_val,
            124 equip_slots: opt_ordmap_str,
            125 slotted_talismans: opt_val,
            126 slotted_phu_bao: opt_val,
            127 talisman_pouch: opt_val,
            128 techniques: techniques,
            129 observer_watched: opt_bool,
            130 deserted: opt_bool,
            131 tree_nodes: tree_nodes,
            132 way_nodes_open: opt_val,
            133 ways_unlocked: opt_val,
            134 side_tree_ranks: opt_val,
            135 dao_do_masteries: opt_val,
            136 skills: opt_skills,
            137 capabilities: opt_val,
            138 npc_traits: opt_npc_traits,
            139 traits: vec_val,
            140 perks: vec_val,
            141 tags: vec_val,
            142 beasts: vec_val,
            143 insect_colonies: opt_val,
            144 formations: opt_val,
            145 known_blueprints: vec_val,
            146 known_diagrams: vec_val,
            147 known_talisman_patterns: vec_val,
            148 breakthrough_ages: opt_val,
            149 attempt_log: vec_val,
            150 pill_uses: opt_val,
            151 cap_used: opt_val,
            152 fight_meters: opt_val,
            153 active_visits: opt_val,
            154 met_list: vec_val,
            155 tie_rows: vec_tie_rows,
            156 interaction_buffs: opt_val,
            157 interaction_flags: opt_val,
            158 tribulation_buffs: opt_val,
            159 quest_boons: opt_val,
            160 player_milestones: opt_val,
            161 wants: opt_val,
            162 secret: opt_val,
            163 secrets: opt_val,
            164 agent: opt_val,
            165 memories: vec_val,
            166 life_ledger: vec_val,
            167 extras: ordmap_val,
        }
    };
}

macro_rules! count_p {
    ($c:expr, $p:expr, $f:ident, req_str) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, req_bool) => {
        if $p.$f {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, req_i64) => {
        if $p.$f != 0 {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, req_f64) => {
        if $p.$f.to_bits() != 0 {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, vec_str) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, vec_val) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, vec_tie_rows) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, tree_nodes) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, techniques) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, ordmap_val) => {
        if !$p.$f.is_empty() {
            $c += 1;
        }
    };
    ($c:expr, $p:expr, $f:ident, $other:ident) => {
        if $p.$f.is_some() {
            $c += 1;
        }
    };
}

macro_rules! write_p {
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, req_str) => {
        if !$p.$f.is_empty() { $w.push($i); $w.put_str(&$p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, req_bool) => {
        if $p.$f { $w.push($i); $w.put_bool(true); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, req_i64) => {
        if $p.$f != 0 { $w.push($i); $w.put_zigzag($p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, req_f64) => {
        if $p.$f.to_bits() != 0 { $w.push($i); $w.put_f64($p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_str) => {
        if let Some(v) = &$p.$f { $w.push($i); $w.put_str(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_bool) => {
        if let Some(v) = $p.$f { $w.push($i); $w.put_bool(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_i64) => {
        if let Some(v) = $p.$f { $w.push($i); $w.put_zigzag(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_f64) => {
        if let Some(v) = $p.$f { $w.push($i); $w.put_f64(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_val) => {
        if let Some(v) = &$p.$f { $w.push($i); $w.put_val(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, vec_str) => {
        if !$p.$f.is_empty() { $w.push($i); $w.put_vec_str(&$p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, vec_val) => {
        if !$p.$f.is_empty() { $w.push($i); $w.put_vec_val(&$p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, ordmap_val) => {
        if !$p.$f.is_empty() { $w.push($i); $w.put_ordmap_val(&$p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_ordmap_str) => {
        if let Some(v) = &$p.$f { $w.push($i); $w.put_ordmap_str(v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, tree_nodes) => {
        if !$p.$f.is_empty() { $w.push($i); put_tree_nodes($w, &$p.$f); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, techniques) => {
        if !$p.$f.is_empty() { $w.push($i); $w.put_techniques(&$p.$f, $refs); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_thien_phu) => {
        if let Some(v) = &$p.$f { $w.push($i); put_thien_phu($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_bond) => {
        if let Some(v) = &$p.$f { $w.push($i); put_bond($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_bt_fate) => {
        if let Some(v) = &$p.$f { $w.push($i); put_bt_fate($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_diagram) => {
        if let Some(v) = &$p.$f { $w.push($i); put_diagram($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_skills) => {
        if let Some(v) = &$p.$f { $w.push($i); put_skills($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, opt_npc_traits) => {
        if let Some(v) = &$p.$f { $w.push($i); put_npc_traits($w, v); }
    };
    ($w:expr, $p:expr, $refs:expr, $i:expr, $f:ident, vec_tie_rows) => {
        if !$p.$f.is_empty() { $w.push($i); put_tie_rows($w, &$p.$f); }
    };
}

macro_rules! read_p {
    ($r:expr, $pool:expr, $p:expr, $f:ident, req_str) => {
        $p.$f = $r.str()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, req_bool) => {
        $p.$f = $r.bool()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, req_i64) => {
        $p.$f = $r.i64()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, req_f64) => {
        $p.$f = $r.f64()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_str) => {
        $p.$f = Some($r.str()?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_bool) => {
        $p.$f = Some($r.bool()?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_i64) => {
        $p.$f = Some($r.i64()?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_f64) => {
        $p.$f = Some($r.f64()?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_val) => {
        $p.$f = Some($r.val(MAX_MSGPACK_DEPTH)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, vec_str) => {
        $p.$f = $r.vec_str()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, vec_val) => {
        $p.$f = $r.vec_val()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, ordmap_val) => {
        $p.$f = $r.ordmap_val()?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_ordmap_str) => {
        $p.$f = Some($r.ordmap_str()?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, tree_nodes) => {
        $p.$f = read_tree_nodes($r)?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, techniques) => {
        $p.$f = read_techniques($r, $pool)?;
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_thien_phu) => {
        $p.$f = Some(read_thien_phu($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_bond) => {
        $p.$f = Some(read_bond($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_bt_fate) => {
        $p.$f = Some(read_bt_fate($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_diagram) => {
        $p.$f = Some(read_diagram($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_skills) => {
        $p.$f = Some(read_skills($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, opt_npc_traits) => {
        $p.$f = Some(read_npc_traits($r)?);
    };
    ($r:expr, $pool:expr, $p:expr, $f:ident, vec_tie_rows) => {
        $p.$f = read_tie_rows($r)?;
    };
}

pub(crate) fn write_person(w: &mut Writer<'_>, p: &PersonRecord, refs: &[(String, Option<u32>)]) {
    let mut cnt = 0_u8;
    macro_rules! do_count { ($($i:literal $f:ident : $k:ident,)*) => { $(count_p!(cnt, p, $f, $k);)* }; }
    person_fields!(do_count);
    w.push(cnt);
    macro_rules! do_write { ($($i:literal $f:ident : $k:ident,)*) => { $(write_p!(w, p, refs, $i, $f, $k);)* }; }
    person_fields!(do_write);
}

pub(crate) fn read_person(
    r: &mut Reader<'_>,
    pool: &[Arc<PersonTechDefRecord>],
) -> SimResult<PersonRecord> {
    let cnt = usize::from(r.u8()?);
    let mut p = PersonRecord::default();
    for _ in 0..cnt {
        let idx = r.u8()?;
        macro_rules! do_read {
            ($($fi:literal $f:ident : $k:ident,)*) => {
                match idx {
                    $($fi => { read_p!(r, pool, p, $f, $k); })*
                    _ => return Err(corrupt("unknown PersonRecord field index")),
                }
            };
        }
        person_fields!(do_read);
    }
    Ok(p)
}

fn put_tree_nodes(w: &mut Writer<'_>, nodes: &[u32]) {
    let fits_u16 = nodes.iter().all(|&n| n <= u32::from(u16::MAX));
    if fits_u16 {
        w.put_usize(1 + nodes.len() * 2);
        w.push(0);
        for &n in nodes {
            w.extend(&(n as u16).to_le_bytes());
        }
    } else {
        w.put_usize(1 + nodes.len() * 4);
        w.push(1);
        for &n in nodes {
            w.extend(&n.to_le_bytes());
        }
    }
}

fn read_tree_nodes(r: &mut Reader<'_>) -> SimResult<Vec<u32>> {
    let raw = r.bytes()?;
    let Some((&tag, rest)) = raw.split_first() else {
        return Ok(Vec::new());
    };
    match tag {
        0 if rest.len().is_multiple_of(2) => Ok(rest
            .as_chunks::<2>()
            .0
            .iter()
            .map(|&c| u32::from(u16::from_le_bytes(c)))
            .collect()),
        1 if rest.len().is_multiple_of(4) => Ok(rest
            .as_chunks::<4>()
            .0
            .iter()
            .map(|&c| u32::from_le_bytes(c))
            .collect()),
        _ => Err(corrupt("invalid tree_nodes blob")),
    }
}

fn put_thien_phu(w: &mut Writer<'_>, v: &ThienPhuRecord) {
    w.put_f64(v.ngo_tinh);
    w.put_f64(v.can_cot);
    w.put_f64(v.than_hon);
    w.put_f64(v.khi_van);
    w.put_f64(v.dao_tam);
    w.put_f64(v.mi_luc);
    w.put_f64(v.nghi_luc);
}
fn read_thien_phu(r: &mut Reader<'_>) -> SimResult<ThienPhuRecord> {
    Ok(ThienPhuRecord {
        ngo_tinh: r.f64()?,
        can_cot: r.f64()?,
        than_hon: r.f64()?,
        khi_van: r.f64()?,
        dao_tam: r.f64()?,
        mi_luc: r.f64()?,
        nghi_luc: r.f64()?,
    })
}

fn put_bond(w: &mut Writer<'_>, v: &PersonBondRecord) {
    let mut m = 0_u8;
    if v.keeper.is_some() {
        m |= 1;
    }
    if v.rider.is_some() {
        m |= 2;
    }
    if v.event.is_some() {
        m |= 4;
    }
    w.push(m);
    if let Some(s) = &v.keeper {
        w.put_str(s);
    }
    if let Some(s) = &v.rider {
        w.put_str(s);
    }
    w.put_f64(v.since);
    if let Some(s) = &v.event {
        w.put_str(s);
    }
    w.put_str(&v.rule);
}
fn read_bond(r: &mut Reader<'_>) -> SimResult<PersonBondRecord> {
    let m = r.u8()?;
    Ok(PersonBondRecord {
        keeper: if (m & 1) != 0 { Some(r.str()?) } else { None },
        rider: if (m & 2) != 0 { Some(r.str()?) } else { None },
        since: r.f64()?,
        event: if (m & 4) != 0 { Some(r.str()?) } else { None },
        rule: r.str()?,
    })
}

fn put_bt_fate(w: &mut Writer<'_>, v: &BtFateRecord) {
    let mut m = 0_u8;
    if v.realm.is_some() {
        m |= 1;
    }
    if v.ok.is_some() {
        m |= 2;
    }
    w.push(m);
    if let Some(x) = v.realm {
        w.put_zigzag(x);
    }
    if let Some(b) = v.ok {
        w.put_bool(b);
    }
}
fn read_bt_fate(r: &mut Reader<'_>) -> SimResult<BtFateRecord> {
    let m = r.u8()?;
    Ok(BtFateRecord {
        realm: if (m & 1) != 0 { Some(r.i64()?) } else { None },
        ok: if (m & 2) != 0 { Some(r.bool()?) } else { None },
    })
}

fn put_diagram(w: &mut Writer<'_>, v: &PersonDiagramRecord) {
    let mut m = 0_u8;
    if v.diagram_id.is_some() {
        m |= 1;
    }
    if v.lay_mode.is_some() {
        m |= 2;
    }
    if v.offense_talisman.is_some() {
        m |= 4;
    }
    if v.defense_talisman.is_some() {
        m |= 8;
    }
    if !v.slots.is_empty() {
        m |= 16;
    }
    w.push(m);
    w.put_str(&v.id);
    if let Some(s) = &v.diagram_id {
        w.put_str(s);
    }
    w.put_zigzag(v.level);
    w.put_vec_str(&v.placement);
    w.put_bool(v.lay);
    if let Some(s) = &v.lay_mode {
        w.put_str(s);
    }
    if let Some(s) = &v.offense_talisman {
        w.put_str(s);
    }
    if let Some(s) = &v.defense_talisman {
        w.put_str(s);
    }
    if !v.slots.is_empty() {
        w.put_usize(v.slots.len());
        for s in &v.slots {
            let sm = u8::from(s.art_id.is_some()) | (u8::from(s.condition.is_some()) << 1);
            w.push(sm);
            if let Some(a) = &s.art_id {
                w.put_str(a);
            }
            if let Some(c) = &s.condition {
                w.put_str(c);
            }
        }
    }
}
fn read_diagram(r: &mut Reader<'_>) -> SimResult<PersonDiagramRecord> {
    let m = r.u8()?;
    let id = r.str()?;
    let diagram_id = if (m & 1) != 0 { Some(r.str()?) } else { None };
    let level = r.i64()?;
    let placement = r.vec_str()?;
    let lay = r.bool()?;
    let lay_mode = if (m & 2) != 0 { Some(r.str()?) } else { None };
    let offense_talisman = if (m & 4) != 0 { Some(r.str()?) } else { None };
    let defense_talisman = if (m & 8) != 0 { Some(r.str()?) } else { None };
    let slots = if (m & 16) != 0 {
        let n = r.len()?;
        let mut svec = Vec::with_capacity(n);
        for _ in 0..n {
            let sm = r.u8()?;
            svec.push(DiagramSlotRecord {
                art_id: if (sm & 1) != 0 { Some(r.str()?) } else { None },
                condition: if (sm & 2) != 0 { Some(r.str()?) } else { None },
            });
        }
        svec
    } else {
        Vec::new()
    };
    Ok(PersonDiagramRecord {
        id,
        diagram_id,
        level,
        placement,
        lay,
        lay_mode,
        offense_talisman,
        defense_talisman,
        slots,
    })
}

fn put_skills(w: &mut Writer<'_>, m: &OrdMap<String, SkillEntryRecord>) {
    w.put_usize(m.len());
    for (k, v) in m.iter() {
        w.put_key(k);
        w.put_zigzag(v.level);
        w.put_f64(v.xp);
    }
}
fn read_skills(r: &mut Reader<'_>) -> SimResult<OrdMap<String, SkillEntryRecord>> {
    let n = r.len()?;
    let mut out = OrdMap::new();
    for _ in 0..n {
        let k = r.key()?;
        out.insert(
            k,
            SkillEntryRecord {
                level: r.i64()?,
                xp: r.f64()?,
            },
        );
    }
    Ok(out)
}

fn put_npc_traits(w: &mut Writer<'_>, v: &NpcTraitsRecord) {
    let mut m = 0_u16;
    if !v.personality.is_empty() {
        m |= 1;
    }
    if v.calling.is_some() {
        m |= 2;
    }
    if v.upbringing.is_some() {
        m |= 4;
    }
    if v.lifestyle.is_some() {
        m |= 8;
    }
    if !v.fate.is_empty() {
        m |= 16;
    }
    if !v.path.is_empty() {
        m |= 32;
    }
    if !v.health.is_empty() {
        m |= 64;
    }
    if !v.gained.is_empty() {
        m |= 128;
    }
    if !v.talent.is_empty() {
        m |= 256;
    }
    if v.coping.is_some() {
        m |= 512;
    }
    w.extend(&m.to_le_bytes());
    if (m & 1) != 0 {
        w.put_vec_str(&v.personality);
    }
    if let Some(s) = &v.calling {
        w.put_str(s);
    }
    if let Some(s) = &v.upbringing {
        w.put_str(s);
    }
    if let Some(s) = &v.lifestyle {
        w.put_str(s);
    }
    if (m & 16) != 0 {
        w.put_vec_str(&v.fate);
    }
    if (m & 32) != 0 {
        w.put_vec_str(&v.path);
    }
    if (m & 64) != 0 {
        w.put_vec_str(&v.health);
    }
    if (m & 128) != 0 {
        w.put_usize(v.gained.len());
        for g in &v.gained {
            w.put_str(&g.id);
            w.put_zigzag(g.expires);
            w.put_str(&g.target);
            w.put_bool(g.authored);
        }
    }
    if (m & 256) != 0 {
        w.put_usize(v.talent.len());
        for t in &v.talent {
            w.put_str(&t.id);
            w.put_zigzag(t.tier);
        }
    }
    if let Some(c) = &v.coping {
        w.put_str(&c.id);
        w.put_zigzag(c.expires);
        w.put_zigzag(c.refreshes);
        w.put_bool(c.hardened);
    }
}
fn read_npc_traits(r: &mut Reader<'_>) -> SimResult<NpcTraitsRecord> {
    let mb = r.slice(2)?;
    let m = u16::from_le_bytes([mb[0], mb[1]]);
    let personality = if (m & 1) != 0 {
        r.vec_str()?
    } else {
        Vec::new()
    };
    let calling = if (m & 2) != 0 { Some(r.str()?) } else { None };
    let upbringing = if (m & 4) != 0 { Some(r.str()?) } else { None };
    let lifestyle = if (m & 8) != 0 { Some(r.str()?) } else { None };
    let fate = if (m & 16) != 0 {
        r.vec_str()?
    } else {
        Vec::new()
    };
    let path = if (m & 32) != 0 {
        r.vec_str()?
    } else {
        Vec::new()
    };
    let health = if (m & 64) != 0 {
        r.vec_str()?
    } else {
        Vec::new()
    };
    let gained = if (m & 128) != 0 {
        let n = r.len()?;
        let mut g = Vec::with_capacity(n);
        for _ in 0..n {
            g.push(GainedTraitRecord {
                id: r.str()?,
                expires: r.i64()?,
                target: r.str()?,
                authored: r.bool()?,
            });
        }
        g
    } else {
        Vec::new()
    };
    let talent = if (m & 256) != 0 {
        let n = r.len()?;
        let mut t = Vec::with_capacity(n);
        for _ in 0..n {
            t.push(TalentTraitRecord {
                id: r.str()?,
                tier: r.i64()?,
            });
        }
        t
    } else {
        Vec::new()
    };
    let coping = if (m & 512) != 0 {
        Some(CopingTraitRecord {
            id: r.str()?,
            expires: r.i64()?,
            refreshes: r.i64()?,
            hardened: r.bool()?,
        })
    } else {
        None
    };
    Ok(NpcTraitsRecord {
        personality,
        calling,
        upbringing,
        lifestyle,
        fate,
        path,
        health,
        gained,
        talent,
        coping,
    })
}

fn put_tie_rows(w: &mut Writer<'_>, v: &[TieRowRecord]) {
    w.put_usize(v.len());
    for t in v {
        w.put_key(&t.stat);
        w.put_f64(t.value);
        w.put_key(&t.source);
        w.put_str(&t.with);
    }
}
fn read_tie_rows(r: &mut Reader<'_>) -> SimResult<Vec<TieRowRecord>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(n);
    for _ in 0..n {
        out.push(TieRowRecord {
            stat: r.key()?,
            value: r.f64()?,
            source: r.key()?,
            with: r.str()?,
        });
    }
    Ok(out)
}
