//! Sparse binary encoder/decoder for `PersonRecord` (177 fields -> ~37 present on avg).

use std::sync::Arc;

use sim_core::SimResult;
use sim_data::PersonRecord;
use sim_data::records_entities::PersonTechDefRecord;

#[path = "save_sparse_people_nested.rs"]
mod save_sparse_people_nested;
use save_sparse_people_nested::{
    put_bond, put_bt_fate, put_diagram, put_npc_traits, put_skills, put_thien_phu, put_tie_rows,
    put_tree_nodes, read_bond, read_bt_fate, read_diagram, read_npc_traits, read_skills,
    read_thien_phu, read_tie_rows, read_tree_nodes,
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
            168 gp_access_toggles: opt_val,
            169 bonus_mastery_points: opt_i64,
            170 avatar_way_id: opt_str,
            171 prep_choice_presets: opt_val,
            172 stored_jade_art: opt_str,
            173 si_chosen_tag: opt_str,
            174 former_sect_id: opt_str,
            175 milestone_founded_clan: opt_bool,
            176 signature_forged_item_name: opt_str,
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

pub(crate) fn write_person(w: &mut Writer<'_>, p: &PersonRecord, refs: &[Option<u32>]) {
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
    const N_FIELDS: usize = 177;
    const { assert!(N_FIELDS <= 192) };
    let cnt = usize::from(r.u8()?);
    if cnt > N_FIELDS {
        return Err(corrupt("PersonRecord field count out of bounds"));
    }
    let mut seen = [0_u64; 3];
    let mut p = PersonRecord::default();
    for _ in 0..cnt {
        let idx = r.u8()?;
        let i = usize::from(idx);
        if i >= N_FIELDS {
            return Err(corrupt("unknown PersonRecord field index"));
        }
        let Some(word) = seen.get_mut(i >> 6) else {
            return Err(corrupt("unknown PersonRecord field index"));
        };
        let bit = 1_u64 << (i & 63);
        if (*word & bit) != 0 {
            return Err(corrupt("duplicate PersonRecord field index"));
        }
        *word |= bit;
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
