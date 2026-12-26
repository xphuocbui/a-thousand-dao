//! Nested sub-record codecs extracted from `save_sparse_people.rs`.

use sim_core::{OrdMap, SimResult};
use sim_data::records_entities::{
    BtFateRecord, CopingTraitRecord, DiagramSlotRecord, GainedTraitRecord, NpcTraitsRecord,
    PersonBondRecord, PersonDiagramRecord, SkillEntryRecord, TalentTraitRecord, ThienPhuRecord,
    TieRowRecord,
};

use crate::save_sparse_io::{Reader, Writer, corrupt, safe_cap};

const MAX_PREALLOC_CAP: usize = 4_096;

pub(super) fn put_tree_nodes(w: &mut Writer<'_>, nodes: &[u32]) {
    if nodes.is_empty() {
        w.put_usize(0);
        return;
    }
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

pub(super) fn read_tree_nodes(r: &mut Reader<'_>) -> SimResult<Vec<u32>> {
    let raw = r.bytes()?;
    let Some((&tag, rest)) = raw.split_first() else {
        return Ok(Vec::new());
    };
    match tag {
        0 if !rest.is_empty() && rest.len().is_multiple_of(2) => Ok(rest
            .as_chunks::<2>()
            .0
            .iter()
            .map(|&c| u32::from(u16::from_le_bytes(c)))
            .collect()),
        1 if !rest.is_empty() && rest.len().is_multiple_of(4) => Ok(rest
            .as_chunks::<4>()
            .0
            .iter()
            .map(|&c| u32::from_le_bytes(c))
            .collect()),
        _ => Err(corrupt("invalid tree_nodes blob")),
    }
}

pub(super) fn put_thien_phu(w: &mut Writer<'_>, v: &ThienPhuRecord) {
    w.put_f64(v.ngo_tinh);
    w.put_f64(v.can_cot);
    w.put_f64(v.than_hon);
    w.put_f64(v.khi_van);
    w.put_f64(v.dao_tam);
    w.put_f64(v.mi_luc);
    w.put_f64(v.nghi_luc);
}

pub(super) fn read_thien_phu(r: &mut Reader<'_>) -> SimResult<ThienPhuRecord> {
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

pub(super) fn put_bond(w: &mut Writer<'_>, v: &PersonBondRecord) {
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

pub(super) fn read_bond(r: &mut Reader<'_>) -> SimResult<PersonBondRecord> {
    let m = r.u8()?;
    if (m & !0x07) != 0 {
        return Err(corrupt("unknown bond bitmask flags"));
    }
    Ok(PersonBondRecord {
        keeper: if (m & 1) != 0 { Some(r.str()?) } else { None },
        rider: if (m & 2) != 0 { Some(r.str()?) } else { None },
        since: r.f64()?,
        event: if (m & 4) != 0 { Some(r.str()?) } else { None },
        rule: r.str()?,
    })
}

pub(super) fn put_bt_fate(w: &mut Writer<'_>, v: &BtFateRecord) {
    let mut m = 0_u8;
    if v.realm.is_some() {
        m |= 1;
    }
    if v.ok.is_some() {
        m |= 2;
    }
    if v.authored.is_some() {
        m |= 4;
    }
    w.push(m);
    if let Some(x) = v.realm {
        w.put_zigzag(x);
    }
    if let Some(b) = v.ok {
        w.put_bool(b);
    }
    if let Some(a) = v.authored {
        w.put_bool(a);
    }
}

pub(super) fn read_bt_fate(r: &mut Reader<'_>) -> SimResult<BtFateRecord> {
    let m = r.u8()?;
    if (m & !0x07) != 0 {
        return Err(corrupt("unknown bt_fate bitmask flags"));
    }
    Ok(BtFateRecord {
        realm: if (m & 1) != 0 { Some(r.i64()?) } else { None },
        ok: if (m & 2) != 0 { Some(r.bool()?) } else { None },
        authored: if (m & 4) != 0 { Some(r.bool()?) } else { None },
    })
}

pub(super) fn put_diagram(w: &mut Writer<'_>, v: &PersonDiagramRecord) {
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

pub(super) fn read_diagram(r: &mut Reader<'_>) -> SimResult<PersonDiagramRecord> {
    let m = r.u8()?;
    if (m & !0x1f) != 0 {
        return Err(corrupt("unknown diagram bitmask flags"));
    }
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
        let mut svec = Vec::with_capacity(safe_cap(n, 1, r.remaining(), MAX_PREALLOC_CAP));
        for _ in 0..n {
            let sm = r.u8()?;
            if (sm & !0x03) != 0 {
                return Err(corrupt("unknown diagram slot bitmask flags"));
            }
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

pub(super) fn put_skills(w: &mut Writer<'_>, m: &OrdMap<String, SkillEntryRecord>) {
    w.put_usize(m.len());
    for (k, v) in m.iter() {
        w.put_key(k);
        w.put_zigzag(v.level);
        w.put_f64(v.xp);
    }
}

pub(super) fn read_skills(r: &mut Reader<'_>) -> SimResult<OrdMap<String, SkillEntryRecord>> {
    let n = r.len()?;
    let mut out = OrdMap::with_capacity(safe_cap(n, 10, r.remaining(), MAX_PREALLOC_CAP));
    for _ in 0..n {
        let k = r.key()?;
        let rec = SkillEntryRecord {
            level: r.i64()?,
            xp: r.f64()?,
        };
        if out.insert(k, rec).is_some() {
            return Err(corrupt("duplicate map key"));
        }
    }
    Ok(out)
}

pub(super) fn put_npc_traits(w: &mut Writer<'_>, v: &NpcTraitsRecord) {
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

pub(super) fn read_npc_traits(r: &mut Reader<'_>) -> SimResult<NpcTraitsRecord> {
    let mb = r.slice(2)?;
    let m = u16::from_le_bytes([mb[0], mb[1]]);
    if (m & !0x03ff) != 0 {
        return Err(corrupt("unknown npc_traits bitmask flags"));
    }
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
        let mut g = Vec::with_capacity(safe_cap(n, 4, r.remaining(), MAX_PREALLOC_CAP));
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
        let mut t = Vec::with_capacity(safe_cap(n, 2, r.remaining(), MAX_PREALLOC_CAP));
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

pub(super) fn put_tie_rows(w: &mut Writer<'_>, v: &[TieRowRecord]) {
    w.put_usize(v.len());
    for t in v {
        w.put_key(&t.stat);
        w.put_f64(t.value);
        w.put_key(&t.source);
        w.put_str(&t.with);
    }
}

pub(super) fn read_tie_rows(r: &mut Reader<'_>) -> SimResult<Vec<TieRowRecord>> {
    let n = r.len()?;
    let mut out = Vec::with_capacity(safe_cap(n, 11, r.remaining(), MAX_PREALLOC_CAP));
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
