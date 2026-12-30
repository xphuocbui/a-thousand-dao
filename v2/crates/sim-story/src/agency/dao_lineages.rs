//! Named Blood (*Huyết Mạch*) and Master-Disciple (*Sư Môn*) Dao Lineages
//! (`design/gdd/dynamic-ages-and-lineages.md` #52 Rules 10-11, Formula E; `RC15-4B-P2-03`).
//!
//! Phase-1 foundation persisted in `db.world.w_world_ledgers["dao_lineages"]`.
//! Consumes zero `session.rng` draws; cap eviction (`<= 128`) honors GDD Rule 10 protection.

use serde_json::{Map, Value, json};
use sim_core::{EventId, OrdMap, PersonId, fnv1a_32_str, gmath};
use sim_data::{EventRecord, PersonRecord};
use sim_state::WorldDb;

/// Global hard ceiling on persisted lineage records (GDD #52 Rule 10).
pub const MAX_LINEAGES: usize = 128;
/// Bounded sample cap on `member_ids` per lineage.
pub const MAX_MEMBER_IDS: usize = 16;
/// Non-stacking hard ceiling on inheritable cultivation bonus (Formula E).
pub const CULT_BONUS_CAP: f64 = 0.08;
/// Non-stacking hard ceiling on inheritable breakthrough bonus (Formula E).
pub const BT_BONUS_CAP: f64 = 0.03;
/// Bloodline (*Huyết Mạch*) lineage kind slug.
pub const KIND_BLOOD: &str = "blood";
/// Master-Disciple (*Sư Môn*) lineage kind slug.
pub const KIND_SU_MON: &str = "su_mon";
/// Canonical 24 two-syllable Hán-Việt compound surnames (`|`-delimited) preserved intact during extraction.
pub const COMPOUND_SURNAMES: &str = "Công Tôn|Thượng Quan|Tư Không|Độc Cô|Âu Dương|Nam Cung|Gia Cát|Đông Phương|Tây Môn|Mộ Dung|Hoàng Phủ|Hạ Hầu|Lệnh Hồ|Vũ Văn|Trưởng Tôn|Bách Lý|Đoan Mộc|Tư Mã|Tư Đồ|Huyền Minh|Bắc Minh|Đông Quách|Hiên Viên|Uất Trì";

const TIERS: [(f64, f64, f64); 4] = [
    (0.0, 0.0, 0.0),
    (25.0, 0.025, 0.01),
    (100.0, 0.05, 0.02),
    (250.0, 0.08, 0.03),
];
const VI_SM_SFX: &str = " nhất mạch| tông mạch| đạo thống| sư môn| truyền thừa";
const EN_SM_SFX: &str = "dao lineage|lineage|school|teaching line|inheritance";
const ALL_SM_SFX: &str = "nhất mạch|tông mạch|mạch|đạo thống|sư môn|truyền thừa|dao lineage|lineage|school|teaching line|inheritance";
const BL_PFX: &str =
    "house of |clan of |dynasty of |gia tộc |thế gia |chi tộc |tông tộc |huyết mạch ";
const EN_BL_SFX: &str = " clan| house| dynasty| bloodline";
const BL_MARKS: &str =
    "gia tộc|thế gia|chi tộc|tông tộc|huyết mạch|tộc|clan|house|dynasty|bloodline";

type EvictRow = (u8, u8, i64, i64, i64, String);

/// Non-stacking, hard-clamped Formula E lineage bonus pair.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct LineageBonus {
    /// Cultivation rate bonus (`0.0..=0.08`).
    pub cult_bonus: f64,
    /// Breakthrough bonus (`0.0..=0.03`).
    pub bt_bonus: f64,
}

/// Request payload for [`register_lineage`].
#[derive(Debug, Clone)]
pub struct RegisterLineageReq<'a> {
    /// Founding person ID.
    pub founder_id: PersonId,
    /// `"blood"` or `"su_mon"`.
    pub kind: &'a str,
    /// Optional explicit lineage display name (formatted automatically when empty).
    pub lineage_name: &'a str,
    /// Calendar year founded.
    pub founded_year: i32,
    /// Optional sect ID override (defaults to founder's `sect_id`).
    pub sect_id: &'a str,
    /// Initial cumulative renown points.
    pub initial_points: f64,
    /// Whether to log a `"lineage_founded"` event into `db.events`.
    pub emit_event: bool,
    /// Season index (`0..=3`) for logged event.
    pub season: u32,
}

/// Converts cumulative `renown_points` into discrete Renown tier (`0..=3`).
#[must_use]
pub fn renown_tier_for_points(pts: f64) -> i64 {
    TIERS.iter().rposition(|t| pts >= t.0).unwrap_or(0) as i64
}

/// Computes strictly clamped Formula E bonuses for a renown tier (`0..=3`) and `blessed` flag.
#[must_use]
pub fn bonuses_for_tier(renown_tier: i64, blessed: bool) -> LineageBonus {
    let (_, c, bt) = TIERS[renown_tier.clamp(0, 3) as usize];
    let b = f64::from(u8::from(blessed));
    LineageBonus {
        cult_bonus: gmath::clamp_f64(c + b * 0.02, 0.0, CULT_BONUS_CAP),
        bt_bonus: gmath::clamp_f64(bt + b * 0.01, 0.0, BT_BONUS_CAP),
    }
}

/// Extracts the Hán-Việt surname from `full_name`, preserving all 24 two-syllable compound surnames.
#[must_use]
pub fn extract_surname(full_name: &str) -> String {
    let mut it = full_name.split_whitespace();
    let Some(a) = it.next() else {
        return String::new();
    };
    if let Some(b) = it.next() {
        let t = format!("{a} {b}");
        let lo = t.to_lowercase();
        if COMPOUND_SURNAMES.split('|').any(|s| s.to_lowercase() == lo) {
            return t;
        }
    }
    a.to_owned()
}

fn trim_tok(s: &str, lo: &str, pats: &str, pfx: bool) -> Option<String> {
    let p = pats
        .split('|')
        .find(|k| (pfx && lo.starts_with(k)) || (!pfx && lo.ends_with(k)))?;
    let (n, tot) = (p.chars().count(), s.chars().count());
    let r: String = s.chars().skip(usize::from(pfx) * n).take(tot - n).collect();
    Some(r.trim().to_owned())
}

/// Formats a `su_mon` lineage display name (`"en"` -> `"{founder} Inheritance"`, `"vi"` -> `"{founder} Nhất Mạch"`).
#[must_use]
pub fn format_su_mon_name(founder_name: &str, locale: &str) -> String {
    let mut c = founder_name.trim().to_owned();
    let lo = c.to_lowercase();
    if c.is_empty() {
        return c;
    }
    if locale.trim().to_ascii_lowercase().starts_with("en") {
        c = trim_tok(&c, &lo, VI_SM_SFX, false).unwrap_or(c);
        let l2 = c.to_lowercase();
        if c.is_empty() || EN_SM_SFX.split('|').any(|k| l2.ends_with(k)) {
            c
        } else {
            format!("{c} Inheritance")
        }
    } else if ALL_SM_SFX.split('|').any(|k| lo.ends_with(k)) {
        c
    } else {
        format!("{c} Nhất Mạch")
    }
}

/// Formats a blood lineage display name (`"en"` -> `"House of {surname}"`, `"vi"` -> `"Gia Tộc {surname}"`).
#[must_use]
pub fn format_blood_name(surname: &str, locale: &str) -> String {
    let mut c = surname.trim().to_owned();
    let lo = c.to_lowercase();
    if c.is_empty() {
        return c;
    }
    if !locale.trim().to_ascii_lowercase().starts_with("en") {
        let m = BL_MARKS
            .split('|')
            .any(|x| lo.starts_with(x) || lo.ends_with(x));
        return if m {
            c
        } else {
            format!("Gia Tộc {}", extract_surname(&c))
        };
    }
    if EN_BL_SFX.split('|').any(|k| lo.ends_with(k)) {
        return c;
    }
    if let Some(r) = trim_tok(&c, &lo, BL_PFX, true).filter(|r| !r.is_empty()) {
        c = r;
    }
    format!("House of {}", extract_surname(&c))
}

/// Ensures `db.world.w_world_ledgers["dao_lineages"]` exists as a JSON object map
/// without using any panic macros (`RC16-4B-P1-13`).
pub fn ensure_store(db: &mut WorldDb) -> Option<&mut Map<String, Value>> {
    let l = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    if !matches!(l.get("dao_lineages"), Some(Value::Object(_))) {
        l.insert("dao_lineages".into(), Value::Object(Map::new()));
    }
    l.get_mut("dao_lineages").and_then(Value::as_object_mut)
}

fn person_blood_lineage_id(p: &PersonRecord) -> &str {
    p.dao_lineage_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            p.extras
                .get("dao_lineage_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
}

fn person_su_mon_lineage_id(p: &PersonRecord) -> &str {
    p.su_mon_lineage_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            p.extras
                .get("su_mon_lineage_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
}

fn sref(db: &WorldDb) -> Option<&Map<String, Value>> {
    db.world
        .w_world_ledgers
        .as_ref()?
        .get("dao_lineages")?
        .as_object()
}
fn jstr<'a>(m: &'a Map<String, Value>, k: &str) -> &'a str {
    m.get(k).and_then(Value::as_str).unwrap_or("").trim()
}
fn ji64(m: &Map<String, Value>, k: &str) -> i64 {
    m.get(k).and_then(Value::as_i64).unwrap_or(0)
}
fn jf64(m: &Map<String, Value>, k: &str) -> f64 {
    m.get(k).and_then(Value::as_f64).unwrap_or(0.0)
}
fn p_of<'a>(db: &'a WorldDb, s: &str) -> Option<&'a PersonRecord> {
    s.parse::<PersonId>().ok().and_then(|i| db.people.get(i))
}
fn jstrs(m: &Map<String, Value>, k: &str) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(Value::Array(a)) = m.get(k) {
        for s in a.iter().filter_map(Value::as_str).map(str::trim) {
            if !s.is_empty() {
                out.push(s.to_owned());
            }
        }
    }
    out
}
fn put_bonuses(lin: &mut Map<String, Value>, tier: i64, blessed: bool) {
    let b = bonuses_for_tier(tier, blessed);
    lin.insert("cult_bonus".into(), json!(b.cult_bonus));
    lin.insert("bt_bonus".into(), json!(b.bt_bonus));
}
fn push_mem(db: &WorldDb, mems: &mut Vec<String>, id: String, fid: &str, hid: &str) {
    if mems.contains(&id) {
        return;
    }
    if mems.len() >= MAX_MEMBER_IDS {
        let pos = mems
            .iter()
            .position(|m| m != fid && m != hid && !p_of(db, m).is_some_and(|p| p.alive))
            .or_else(|| mems.iter().position(|m| m != fid && m != hid));
        if let Some(i) = pos {
            mems.remove(i);
        }
    }
    if mems.len() < MAX_MEMBER_IDS {
        mems.push(id);
    }
}

/// Registers a `"blood"` or `"su_mon"` lineage in `w_world_ledgers["dao_lineages"]`.
/// Idempotent per `(founder_id, kind)` and enforces the hard global ceiling (`<= 128`).
pub fn register_lineage(db: &mut WorldDb, req: &RegisterLineageReq<'_>) -> Option<Value> {
    let kind = req.kind.trim().to_ascii_lowercase();
    if kind != KIND_BLOOD && kind != KIND_SU_MON {
        return None;
    }
    let f = db.people.get(req.founder_id)?;
    let (actor, f_sect, f_loc) = (
        f.name.trim().to_owned(),
        f.sect_id.clone().unwrap_or_default(),
        f.location_id.clone().unwrap_or_default(),
    );
    let f_str = req.founder_id.to_string();
    let lid = format!("lin_{kind}_{f_str}");
    if let Some(ex) = sref(db).and_then(|m| m.get(&lid)) {
        return Some(ex.clone());
    }
    let _ = enforce_cap(db, MAX_LINEAGES - 1);
    let (sm, sn) = (kind == KIND_SU_MON, extract_surname(&actor));
    let bare = if sm { &actor } else { &sn };
    let parts = json!({"founder": bare, "surname": sn, "kind": kind, "style": fnv1a_32_str(&format!("lineage_style:{lid}")) % 4});
    let raw = req.lineage_name.trim();
    let name = if !raw.is_empty() && raw != actor && (sm || raw != sn) {
        raw.to_owned()
    } else if sm {
        format_su_mon_name(bare, "vi")
    } else {
        format_blood_name(&sn, "vi")
    };
    let (rsect, pts) = (req.sect_id.trim(), req.initial_points.max(0.0));
    let sect = if rsect.is_empty() {
        f_sect.trim()
    } else {
        rsect
    };
    let rt = renown_tier_for_points(pts);
    let b = bonuses_for_tier(rt, false);
    let entry = json!({
        "id": lid, "name": name, "lineage_parts": parts, "kind": kind, "founder_id": f_str,
        "founded_year": req.founded_year, "sect_id": sect, "renown": rt, "renown_points": pts,
        "cult_bonus": b.cult_bonus, "bt_bonus": b.bt_bonus, "blessed": false, "member_ids": [f_str], "heir_id": "",
    });
    ensure_store(db)?.insert(lid.clone(), entry.clone());
    bind_person_lineage(db, req.founder_id, &lid, &kind, true);
    if req.emit_event
        && let Some(eid) = EventId::from_u32(db.alloc_id("events"))
    {
        let yr = req.founded_year;
        let en_n = if sm {
            format_su_mon_name(bare, "en")
        } else {
            format_blood_name(&sn, "en")
        };
        let en = format!("{actor} established {en_n} in year {yr}.");
        let mut tp = OrdMap::new();
        tp.insert(
            "vi".into(),
            format!("{actor} khai lập {name} vào năm {yr}.").into(),
        );
        tp.insert("en".into(), en.clone().into());
        let d = json!({"lineage_id": lid, "lineage_name": name, "lineage_parts": parts});
        let mut ev = EventRecord {
            id: eid.to_string(),
            year: yr.into(),
            season: req.season.into(),
            text: en,
            event_type: Some("lineage_founded".into()),
            kind: Some(kind),
            news: Some(true),
            text_params: Some(tp),
            people: vec![f_str.into()],
            data: Some(d),
            ..EventRecord::default()
        };
        if !f_loc.is_empty() {
            ev.places.push(f_loc.into());
        }
        db.upsert_event(eid, ev);
    }
    Some(entry)
}

/// Enrolls `pid` into `lid`, keeping `member_ids <= 16` and assigning `heir_id` if vacant.
pub fn enroll_member(db: &mut WorldDb, lid: &str, pid: PersonId) -> bool {
    let (Some(p), Some(l)) = (
        db.people.get(pid),
        sref(db).and_then(|m| m.get(lid)?.as_object()),
    ) else {
        return false;
    };
    let (alive, fid, hid) = (
        p.alive,
        jstr(l, "founder_id").to_owned(),
        jstr(l, "heir_id").to_owned(),
    );
    let k = jstr(l, "kind");
    let kind = [k, KIND_BLOOD][usize::from(k.is_empty())].to_owned();
    let (mut mems, ps) = (jstrs(l, "member_ids"), pid.to_string());
    push_mem(db, &mut mems, ps.clone(), &fid, &hid);
    let set_h = ps != fid && alive && (hid.is_empty() || !p_of(db, &hid).is_some_and(|x| x.alive));
    if let Some(Value::Object(lin)) = ensure_store(db).and_then(|st| st.get_mut(lid)) {
        lin.insert("member_ids".into(), json!(mems));
        if set_h {
            lin.insert("heir_id".into(), ps.into());
        }
    }
    bind_person_lineage(db, pid, lid, &kind, false);
    true
}

/// Adjusts `lid`'s cumulative `renown_points` by `delta`, recomputing tier and Formula E bonuses.
pub fn add_renown(db: &mut WorldDb, lid: &str, delta: f64) -> Option<Value> {
    if !delta.is_finite() {
        return None;
    }
    let lin = ensure_store(db)?.get_mut(lid)?.as_object_mut()?;
    let prev = ji64(lin, "renown").clamp(0, 3) as usize;
    let cur = if lin.contains_key("renown_points") {
        jf64(lin, "renown_points")
    } else {
        TIERS[prev].0
    };
    let pts = (cur + delta).max(0.0);
    let rt = renown_tier_for_points(pts);
    lin.insert("renown_points".into(), json!(pts));
    lin.insert("renown".into(), json!(rt));
    put_bonuses(lin, rt, lin.get("blessed") == Some(&Value::Bool(true)));
    Some(Value::Object(lin.clone()))
}

/// Sets the `blessed` flag on `lid` while honoring Formula E hard ceilings.
pub fn set_blessed(db: &mut WorldDb, lid: &str, blessed: bool) -> Option<Value> {
    let lin = ensure_store(db)?.get_mut(lid)?.as_object_mut()?;
    lin.insert("blessed".into(), blessed.into());
    put_bonuses(lin, ji64(lin, "renown").clamp(0, 3), blessed);
    Some(Value::Object(lin.clone()))
}

/// Elects the highest-realm, oldest, lowest-ID living non-beast heir when `dead_id` dies.
pub fn on_person_death(db: &mut WorldDb, dead_id: PersonId) -> Vec<String> {
    let d = dead_id.to_string();
    let Some(map) = sref(db) else {
        return Vec::new();
    };
    let ds = Some(d.as_str());
    let kids: Vec<String> = db
        .people
        .iter()
        .filter(|(_, p)| p.parent_id.as_deref() == ds || p.co_parent_id.as_deref() == ds)
        .map(|(i, _)| i.to_string())
        .collect();
    let mut ups = Vec::new();
    for (lid, lv) in map {
        let Value::Object(ld) = lv else { continue };
        let (hs, fs) = (jstr(ld, "heir_id"), jstr(ld, "founder_id"));
        if hs != d && (fs != d || (!hs.is_empty() && p_of(db, hs).is_some_and(|p| p.alive))) {
            continue;
        }
        let mut mems = jstrs(ld, "member_ids");
        let extra = [&[][..], &kids[..]][usize::from(matches!(jstr(ld, "kind"), "" | KIND_BLOOD))];
        let mut best: Option<(i64, i64, std::cmp::Reverse<&str>)> = None;
        for c in mems.iter().chain(extra) {
            if c != &d
                && c.as_str() != fs
                && let Some(p) = p_of(db, c).filter(|p| p.alive && !p.is_beast)
            {
                let k = (
                    p.realm_index,
                    (p.age * 1e6).round() as i64,
                    std::cmp::Reverse(c.as_str()),
                );
                best = best.max(Some(k));
            }
        }
        let nh = best.map_or_else(String::new, |x| x.2.0.to_owned());
        if nh == hs {
            continue;
        }
        let had = nh.is_empty() || mems.contains(&nh);
        if !had {
            push_mem(db, &mut mems, nh.clone(), fs, "");
        }
        ups.push((lid.clone(), nh, (!had).then_some(mems)));
    }
    let mut out = Vec::new();
    let mut new_heir_binds: Vec<(PersonId, String, String)> = Vec::new();
    if !ups.is_empty()
        && let Some(st) = ensure_store(db)
    {
        for (lid, nh, nm) in ups {
            if let Some(Value::Object(lin)) = st.get_mut(&lid) {
                let lkind = jstr(lin, "kind").to_owned();
                lin.insert("heir_id".into(), nh.clone().into());
                if let Some(m) = nm {
                    lin.insert("member_ids".into(), json!(m));
                }
                if let Ok(hpid) = nh.parse::<PersonId>() {
                    new_heir_binds.push((
                        hpid,
                        lid.clone(),
                        if lkind.is_empty() {
                            KIND_BLOOD.to_owned()
                        } else {
                            lkind
                        },
                    ));
                }
                out.push(lid);
            }
        }
    }
    for (hpid, lid, lkind) in new_heir_binds {
        bind_person_lineage(db, hpid, &lid, &lkind, false);
    }
    out
}

/// Enforces the hard global ceiling (`<= max_cap`, default `128`) via GDD Rule 10 eviction:
/// unprotected extinct first, protecting `renown_points >= 100`, `observer_watched` (disabled in
/// read-only observer mode per `IC-W16-M2-04`), and living players.
pub fn enforce_cap(db: &mut WorldDb, max_cap: usize) -> usize {
    let lim = max_cap.max(1);
    let Some(map) = sref(db).filter(|m| m.len() > lim) else {
        return 0;
    };
    let pls = db.ledger.player_id().map(|p| p.to_string());
    let readonly_obs = sim_world::pruning::is_readonly_observer_mode(db);
    let obs = |p: &PersonRecord| {
        !readonly_obs
            && (p.observer_watched == Some(true)
                || p.extras.get("observer_watched") == Some(&Value::Bool(true)))
    };
    let mut rows: Vec<EvictRow> = Vec::with_capacity(map.len());
    for (lid, lv) in map {
        let Value::Object(ld) = lv else {
            rows.push((0, 0, i64::MIN, i64::MIN, i64::MIN, lid.clone()));
            continue;
        };
        let mut w = p_of(db, jstr(ld, "founder_id")).is_some_and(obs);
        let (mut liv, mut pl) = (false, false);
        for ms in jstrs(ld, "member_ids") {
            if let Some(mp) = p_of(db, &ms) {
                w |= obs(mp);
                liv |= mp.alive;
                pl |= mp.alive && (mp.is_player || pls.as_deref() == Some(ms.as_str()));
            }
        }
        let pts = jf64(ld, "renown_points");
        let prot = u8::from(pts >= 100.0)
            .max(u8::from(w) * 2)
            .max(u8::from(pl) * 3);
        let (rt, yr, p6) = (
            ji64(ld, "renown"),
            ji64(ld, "founded_year"),
            (pts * 1e6).round() as i64,
        );
        rows.push((prot, u8::from(liv), rt, p6, yr, lid.clone()));
    }
    rows.sort();
    let over = rows.len().saturating_sub(lim);
    let Some(st) = ensure_store(db) else {
        return 0;
    };
    rows.into_iter()
        .take(over)
        .filter(|r| st.remove(&r.5).is_some())
        .count()
}

/// Formula E pure query returning strictly non-stacking, hard-clamped lineage bonuses for `person`.
/// Reads typed `PersonRecord.{dao_lineage_id, su_mon_lineage_id}` first (`IC-W16-M2-07`), falling
/// back to legacy `extras` and ledger membership scans.
#[must_use]
pub fn get_lineage_bonus(db: &WorldDb, person: &PersonRecord) -> LineageBonus {
    let Some(map) = sref(db) else {
        return LineageBonus::default();
    };
    let mut ids: Vec<&Map<String, Value>> = [
        person_blood_lineage_id(person),
        person_su_mon_lineage_id(person),
    ]
    .into_iter()
    .filter(|id| !id.is_empty())
    .filter_map(|id| map.get(id)?.as_object())
    .collect();
    if ids.is_empty() && !person.id.is_empty() {
        let pid = person.id.as_str();
        ids = map
            .values()
            .filter_map(Value::as_object)
            .filter(|ld| {
                jstr(ld, "founder_id") == pid || jstrs(ld, "member_ids").iter().any(|m| m == pid)
            })
            .collect();
    }
    let (mut mc, mut mb) = (0.0_f64, 0.0_f64);
    for ld in ids {
        let c = bonuses_for_tier(
            ji64(ld, "renown"),
            ld.get("blessed") == Some(&Value::Bool(true)),
        );
        mc = mc.max(jf64(ld, "cult_bonus").max(c.cult_bonus));
        mb = mb.max(jf64(ld, "bt_bonus").max(c.bt_bonus));
    }
    LineageBonus {
        cult_bonus: gmath::clamp_f64(mc, 0.0, CULT_BONUS_CAP),
        bt_bonus: gmath::clamp_f64(mb, 0.0, BT_BONUS_CAP),
    }
}

/// Binds typed `PersonRecord.{dao_lineage_id, su_mon_lineage_id}` and clears stale `extras`
/// shadow keys (`RC16-4B-P1-13`, `IC-W16-M2-07`).
fn bind_person_lineage(db: &mut WorldDb, pid: PersonId, lid: &str, kind: &str, founder: bool) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    if founder {
        p.has_ledger_or_biography_milestone = Some(true);
    }
    let cur = person_blood_lineage_id(p).to_owned();
    let (empty, sm_cur) = (cur.is_empty(), cur.starts_with("lin_su_mon_"));
    if kind != KIND_BLOOD {
        p.su_mon_lineage_id = Some(lid.to_owned());
    } else if sm_cur {
        p.su_mon_lineage_id = Some(cur);
    }
    if empty || (kind == KIND_BLOOD && sm_cur) {
        p.dao_lineage_id = Some(lid.to_owned());
    }
    p.extras.shift_remove("dao_lineage_id");
    p.extras.shift_remove("su_mon_lineage_id");
}

/// Milestone completion lineage hook (`RC16-4B-P1-13`, `IC-W16-M2-07`): founds blood/su_mon
/// lineages, awards renown, and enrolls an eligible protégé on `"take_protege"`.
pub(crate) fn apply_milestone_lineage_hook(
    db: &mut WorldDb,
    pid: PersonId,
    kind: &str,
    year: i32,
    season: u32,
) {
    let (blood_id, sumon_id) = db
        .people
        .get(pid)
        .map(|p| {
            (
                person_blood_lineage_id(p).to_owned(),
                person_su_mon_lineage_id(p).to_owned(),
            )
        })
        .unwrap_or_default();
    match kind {
        "found_branch_clan" => {
            let _ = register_lineage(
                db,
                &RegisterLineageReq {
                    founder_id: pid,
                    kind: KIND_BLOOD,
                    lineage_name: "",
                    founded_year: year,
                    sect_id: "",
                    initial_points: 25.0,
                    emit_event: false,
                    season,
                },
            );
        }
        "take_protege" => {
            let has_sumon =
                !sumon_id.is_empty() && sref(db).is_some_and(|m| m.contains_key(&sumon_id));
            let eff_sumon_id = if has_sumon {
                let _ = add_renown(db, &sumon_id, 10.0);
                sumon_id
            } else {
                register_lineage(
                    db,
                    &RegisterLineageReq {
                        founder_id: pid,
                        kind: KIND_SU_MON,
                        lineage_name: "",
                        founded_year: year,
                        sect_id: "",
                        initial_points: 15.0,
                        emit_event: false,
                        season,
                    },
                )
                .and_then(|v| v.get("id").and_then(Value::as_str).map(str::to_owned))
                .unwrap_or_default()
            };
            if !eff_sumon_id.is_empty()
                && let Some(protege_id) = pick_protege_for_lineage(db, pid, &eff_sumon_id)
                && sim_world::ties::Ties::set_master(
                    db,
                    protege_id,
                    Some(pid),
                    i64::from(year) * 4 + i64::from(season),
                )
            {
                let _ = enroll_member(db, &eff_sumon_id, protege_id);
            }
        }
        _ => {
            if !blood_id.is_empty() {
                let _ = add_renown(db, &blood_id, 8.0);
            } else if !sumon_id.is_empty() {
                let _ = add_renown(db, &sumon_id, 8.0);
            }
        }
    }
}

fn is_excluded_protege_pair(
    db: &WorldDb,
    master_id: PersonId,
    master: &PersonRecord,
    cid: PersonId,
    c: &PersonRecord,
) -> bool {
    if master.spouse_id.as_deref() == Some(c.id.as_str())
        || c.spouse_id.as_deref() == Some(master.id.as_str())
        || super::arcs::is_protected_sworn_sibling_pair(db, master_id, cid)
        || sim_rules::interaction_rules::shares_kin_relation(
            &master.id,
            master,
            &c.id,
            c,
            false,
            &[],
            &[],
        )
    {
        return true;
    }
    let Some(tie) = db
        .tie_by_pair(master_id, cid)
        .and_then(|tid| db.ties.get(tid))
    else {
        return false;
    };
    if tie
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|f| !f.is_empty())
    {
        return true;
    }
    tie.pin
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|p| {
            ["dao_lu", "ket_nghia", "kin"].iter().any(|k| {
                p.get(*k)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            })
        })
}

fn pick_protege_for_lineage(db: &WorldDb, master_id: PersonId, lin_id: &str) -> Option<PersonId> {
    let master = db.people.get(master_id)?;
    let master_s = master_id.to_string();
    let m_sect = master.sect_id.as_deref().unwrap_or("");
    let m_loc = master.location_id.as_deref().unwrap_or("");
    let m_realm = master.realm_index;
    let mut ancestors: OrdMap<String, ()> = OrdMap::new();
    let mut cur_m = master.master_id.as_deref().unwrap_or("").trim().to_owned();
    for _ in 0..64 {
        if cur_m.is_empty() || cur_m == master_s || ancestors.contains_key(&cur_m) {
            break;
        }
        ancestors.insert(cur_m.clone(), ());
        cur_m = cur_m
            .parse::<PersonId>()
            .ok()
            .and_then(|mid| db.people.get(mid))
            .and_then(|mp| mp.master_id.as_deref())
            .map(str::trim)
            .unwrap_or("")
            .to_owned();
    }
    let mut best: Option<(u8, std::cmp::Reverse<u32>, PersonId)> = None;
    for &cid in db.living() {
        if cid == master_id {
            continue;
        }
        let Some(c) = db.people.get(cid) else {
            continue;
        };
        if !c.alive
            || c.is_beast
            || c.is_player
            || c.realm_index > m_realm
            || person_su_mon_lineage_id(c) == lin_id
            || ancestors.contains_key(&c.id)
            || ancestors.contains_key(&cid.to_string())
            || is_excluded_protege_pair(db, master_id, master, cid, c)
        {
            continue;
        }
        let cm = c.master_id.as_deref().unwrap_or("");
        let tier = if cm == master_s {
            3_u8
        } else if !cm.is_empty() {
            continue;
        } else if !m_sect.is_empty() && c.sect_id.as_deref() == Some(m_sect) {
            2_u8
        } else if !m_loc.is_empty() && c.location_id.as_deref() == Some(m_loc) {
            1_u8
        } else {
            0_u8
        };
        let key = (tier, std::cmp::Reverse(cid.as_u32()), cid);
        if best.is_none_or(|b| (key.0, key.1) > (b.0, b.1)) {
            best = Some(key);
        }
    }
    best.map(|x| x.2)
}
