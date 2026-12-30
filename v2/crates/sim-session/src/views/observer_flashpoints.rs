//! Curated Observer Turn-1 Opening Flashpoints (`T-078`) split from `observer_god.rs`
//! (`<= 780` LOC).

use serde_json::Value;
use sim_api::OpeningFlashpointDto;
use sim_core::{IdKey, PersonId, PlaceId, SectId};
use sim_data::PersonRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::super::{Lang, display_person_name, place_name, sect_name};
use super::observer_god_helpers::extract_arc_role_pid;
use super::observer_spotlight_helpers::realm_label_localized;
pub(crate) use super::observer_spotlight_helpers::sanitize_census_display_name;

fn is_valid_living_non_census(p: &PersonRecord) -> bool {
    p.alive
        && !p.is_beast
        && !p.is_player
        && p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
        && !p
            .name
            .trim()
            .to_ascii_lowercase()
            .starts_with("censusmortal")
}

fn is_active_sect(s: &sim_data::SectRecord) -> bool {
    let st = s
        .status
        .as_deref()
        .or(s.state.as_deref())
        .unwrap_or("active");
    st != "fallen" && s.fell_year.is_none()
}

fn valid_place(db: &WorldDb, raw: Option<&str>) -> Option<String> {
    let s = raw.map(str::trim).filter(|s| !s.is_empty())?;
    let lid = parse_prefixed_id::<PlaceId>("l", s)?;
    db.places.get(lid).map(|p| p.id.clone())
}

fn valid_sect(db: &WorldDb, raw: Option<&str>) -> Option<String> {
    let s = raw.map(str::trim).filter(|s| !s.is_empty())?;
    let sid = s.parse::<SectId>().ok()?;
    db.sects.get(sid).map(|sec| sec.id.clone())
}

fn valid_person(db: &WorldDb, raw: Option<&str>) -> Option<String> {
    let s = raw.map(str::trim).filter(|s| !s.is_empty())?;
    let pid = s.parse::<PersonId>().ok()?;
    db.people
        .get(pid)
        .filter(|p| !p.is_beast)
        .map(|p| p.id.clone())
}

fn build_border_dispute_fp(
    year: i32,
    season: u32,
    lang: Lang,
    db: &WorldDb,
) -> Option<OpeningFlashpointDto> {
    // 1. Prefer persisted Turn-1 border flashpoint from `w_wars["opening_flashpoints"]`.
    let persisted = db
        .world
        .w_wars
        .as_ref()
        .and_then(|w| w.get("opening_flashpoints"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter().find(|v| {
                matches!(
                    v.get("kind").and_then(Value::as_str),
                    Some("border_feud" | "border_dispute")
                )
            })
        });
    let mut pair: Option<(SectId, SectId, bool)> = None;
    if let Some(fp) = persisted
        && let Some(sids) = fp.get("sect_ids").and_then(Value::as_array)
        && sids.len() >= 2
        && let (Some(sa), Some(sb)) = (
            sids[0].as_str().and_then(|s| s.parse::<SectId>().ok()),
            sids[1].as_str().and_then(|s| s.parse::<SectId>().ok()),
        )
        && sa != sb
        && db.sects.get(sa).is_some_and(is_active_sect)
        && db.sects.get(sb).is_some_and(is_active_sect)
    {
        let esc = fp
            .get("escalated")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        pair = Some((sa, sb, esc));
    }
    // 2. Otherwise pick active war or highest-friction Great Sect rivalry deterministically.
    if pair.is_none() {
        let mut active_greats: Vec<(SectId, &sim_data::SectRecord)> = db
            .sects
            .iter()
            .filter(|(_, s)| is_active_sect(s) && s.kind.as_deref() == Some("great"))
            .collect();
        if active_greats.len() < 2 {
            active_greats = db.sects.iter().filter(|(_, s)| is_active_sect(s)).collect();
        }
        active_greats.sort_by_key(|(sid, _)| sid.get());
        let mut best: Option<(f64, SectId, SectId, bool)> = None;
        for i in 0..active_greats.len() {
            let (sa_id, sa) = active_greats[i];
            for &(sb_id, sb) in active_greats.iter().skip(i + 1) {
                let rel = sa
                    .relation
                    .as_ref()
                    .and_then(|m| m.get(&sb.id))
                    .and_then(Value::as_str)
                    .unwrap_or("peace");
                let att = sa
                    .attitude
                    .as_ref()
                    .and_then(|m| m.get(&sb.id))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let align_clash = if sa.alignment != sb.alignment {
                    20.0
                } else {
                    0.0
                };
                let rel_bonus = match rel {
                    "war" => 200.0,
                    "feud" => 120.0,
                    "truce" => -50.0,
                    _ => 0.0,
                };
                let score = rel_bonus + align_clash - att;
                let better = best.is_none_or(|(bs, _, _, _)| score > bs + 1e-6);
                if better {
                    best = Some((score, sa_id, sb_id, matches!(rel, "war" | "feud")));
                }
            }
        }
        pair = best.map(|(_, a, b, esc)| (a, b, esc));
    }
    let (sa_id, sb_id, escalated) = pair?;
    let (sa, sb) = (db.sects.get(sa_id)?, db.sects.get(sb_id)?);
    let place_id = valid_place(db, sa.hq_place_id.as_deref())
        .or_else(|| valid_place(db, sb.hq_place_id.as_deref()));
    let p_name = place_name(db, place_id.as_deref());
    let mut person_ids = Vec::new();
    for leader_opt in [sa.leader_id.as_deref(), sb.leader_id.as_deref()] {
        if let Some(lid) = leader_opt
            && let Ok(pid) = lid.parse::<PersonId>()
            && db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast)
            && !person_ids.iter().any(|x| x == lid)
        {
            person_ids.push(lid.to_owned());
        }
    }
    let title = match lang {
        Lang::Vi => format!("Tranh Chấp Biên Giới: {} — {}", sa.name, sb.name),
        Lang::Zh => format!("边境争端：{} 与 {}", sa.name, sb.name),
        Lang::En => format!("Border Dispute: {} vs {}", sa.name, sb.name),
    };
    let summary = if escalated {
        match lang {
            Lang::Vi => format!(
                "{} và {} đang căng thẳng đối đầu dọc biên giới.",
                sa.name, sb.name
            ),
            Lang::Zh => format!("{}与{}已在边境剑拔弩张。", sa.name, sb.name),
            Lang::En => format!(
                "Open hostility simmers along the frontier between {} and {}.",
                sa.name, sb.name
            ),
        }
    } else {
        match lang {
            Lang::Vi => format!(
                "Hai đại tông {} và {} tranh đoạt thế lực vùng giáp ranh.",
                sa.name, sb.name
            ),
            Lang::Zh => format!("{}与{}正围绕边疆灵地暗中角力。", sa.name, sb.name),
            Lang::En => format!(
                "Rival powers {} and {} contest border influence.",
                sa.name, sb.name
            ),
        }
    };
    Some(OpeningFlashpointDto {
        id: format!("fp_border_{}_{}", sa.id, sb.id),
        kind: "border_dispute".to_owned(),
        title,
        summary,
        primary_kind: "sect".to_owned(),
        primary_id: sa.id.clone(),
        secondary_id: Some(sb.id.clone()),
        place_id,
        place_name: p_name,
        sect_id: Some(sa.id.clone()),
        person_ids,
        sect_ids: vec![sa.id.clone(), sb.id.clone()],
        year,
        season,
    })
}

fn build_prodigy_breakthrough_fp(
    year: i32,
    season: u32,
    lang: Lang,
    db: &WorldDb,
) -> Option<OpeningFlashpointDto> {
    let mut candidates: Vec<(i64, i64, i32, PersonId, &PersonRecord)> = db
        .people
        .iter()
        .filter(|(_, p)| is_valid_living_non_census(p) && p.age <= 180.0)
        .map(|(pid, p)| (p.realm_index, p.level, -(p.age.round() as i32), pid, p))
        .collect();
    if candidates.is_empty() {
        candidates = db
            .people
            .iter()
            .filter(|(_, p)| is_valid_living_non_census(p))
            .map(|(pid, p)| (p.realm_index, p.level, -(p.age.round() as i32), pid, p))
            .collect();
    }
    candidates.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.cmp(&a.2))
            .then_with(|| a.3.get().cmp(&b.3.get()))
    });
    let (_, _, _, pid_a, pa) = *candidates.first()?;
    let rival = candidates
        .iter()
        .skip(1)
        .find(|(_, _, _, pid_b, pb)| *pid_b != pid_a && pb.sect_id != pa.sect_id);
    let place_id = valid_place(db, pa.location_id.as_deref())
        .or_else(|| valid_place(db, pa.home_id.as_deref()));
    let p_name = place_name(db, place_id.as_deref());
    let realm = realm_label_localized(pa.realm_index, lang);
    let age_y = pa.age.max(0.0).floor() as i32;
    let pa_name = display_person_name(pa);
    let pa_sect_id = valid_sect(db, pa.sect_id.as_deref());
    let s_name = sect_name(db, pa_sect_id.as_deref());
    let mut person_ids = vec![pa.id.clone()];
    let mut sect_ids = Vec::new();
    if let Some(ref sid) = pa_sect_id {
        sect_ids.push(sid.clone());
    }
    let secondary_id = rival.map(|(_, _, _, _, pb)| {
        person_ids.push(pb.id.clone());
        if let Some(sid) = valid_sect(db, pb.sect_id.as_deref())
            && !sect_ids.iter().any(|x| x == &sid)
        {
            sect_ids.push(sid);
        }
        pb.id.clone()
    });
    let title = match lang {
        Lang::Vi => format!("Thiên Kiêu Đột Phá: {pa_name}"),
        Lang::Zh => format!("天骄崛起：{pa_name}"),
        Lang::En => format!("Prodigy Breakthrough: {pa_name}"),
    };
    let summary = match (&s_name, lang) {
        (Some(sn), Lang::Vi) => {
            format!("{pa_name} ({age_y} tuổi, {realm}) của {sn} đang ở ngưỡng đột phá.",)
        }
        (Some(sn), Lang::Zh) => {
            format!("{sn}的{pa_name}（{age_y}岁，{realm}）势头正盛，隐有破境之象。",)
        }
        (Some(sn), Lang::En) => {
            format!("{pa_name} ({age_y}y, {realm}) of {sn} is poised for a realm breakthrough.",)
        }
        (None, Lang::Vi) => {
            format!("Tán tu {pa_name} ({age_y} tuổi, {realm}) nổi danh khắp vùng.",)
        }
        (None, Lang::Zh) => format!("散修{pa_name}（{age_y}岁，{realm}）声名鹊起，震动一方。"),
        (None, Lang::En) => format!(
            "Wandering prodigy {pa_name} ({age_y}y, {realm}) is rising fast across the continent.",
        ),
    };
    Some(OpeningFlashpointDto {
        id: format!("fp_prodigy_{}", pa.id),
        kind: "prodigy_breakthrough".to_owned(),
        title,
        summary,
        primary_kind: "person".to_owned(),
        primary_id: pa.id.clone(),
        secondary_id,
        place_id,
        place_name: p_name,
        sect_id: pa_sect_id,
        person_ids,
        sect_ids,
        year,
        season,
    })
}

fn build_contested_relic_fp(
    year: i32,
    season: u32,
    lang: Lang,
    db: &WorldDb,
) -> Option<OpeningFlashpointDto> {
    enum RelicHolder<'a> {
        Person(&'a PersonRecord),
        Sect(&'a sim_data::SectRecord),
        WildPlace(String),
    }
    let mut relics: Vec<(i64, bool, String, &sim_data::ItemRecord, RelicHolder<'_>)> = db
        .items
        .iter()
        .filter(|(_, it)| {
            it.lost != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && (it.grade.unwrap_or(0) >= 2
                    || it.unique == Some(true)
                    || it.named.as_deref().is_some_and(|s| !s.is_empty()))
        })
        .filter_map(|(_, it)| {
            let owner_clean = it
                .owner_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty());
            let holder = match owner_clean {
                None => {
                    let pl = valid_place(db, it.origin_market.as_deref())?;
                    RelicHolder::WildPlace(pl)
                }
                Some(oid) => {
                    if let Ok(pid) = oid.parse::<PersonId>() {
                        let p = db
                            .people
                            .get(pid)
                            .filter(|p| is_valid_living_non_census(p))?;
                        RelicHolder::Person(p)
                    } else if let Ok(sid) = oid.parse::<SectId>() {
                        let s = db.sects.get(sid).filter(|s| is_active_sect(s))?;
                        RelicHolder::Sect(s)
                    } else {
                        return None;
                    }
                }
            };
            let grade = it.grade.or(it.tier).unwrap_or(0);
            let is_named =
                it.unique == Some(true) || it.named.as_deref().is_some_and(|s| !s.is_empty());
            Some((grade, is_named, it.id.clone(), it, holder))
        })
        .collect();
    relics.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| a.2.cmp(&b.2))
    });
    let (grade, _, _, item, holder) = relics.into_iter().next()?;
    let item_name = item
        .name
        .as_deref()
        .filter(|s| !s.is_empty())
        .unwrap_or(&item.id);
    let (primary_kind, primary_id, place_id, sect_id, person_ids, sect_ids, holder_label) =
        match holder {
            RelicHolder::Person(p) => {
                let pl = valid_place(db, p.location_id.as_deref())
                    .or_else(|| valid_place(db, p.home_id.as_deref()));
                let sid = valid_sect(db, p.sect_id.as_deref());
                let sids = sid.iter().cloned().collect();
                (
                    "person".to_owned(),
                    p.id.clone(),
                    pl,
                    sid,
                    vec![p.id.clone()],
                    sids,
                    display_person_name(p),
                )
            }
            RelicHolder::Sect(s) => {
                let pl = valid_place(db, s.hq_place_id.as_deref());
                (
                    "sect".to_owned(),
                    s.id.clone(),
                    pl,
                    Some(s.id.clone()),
                    Vec::new(),
                    vec![s.id.clone()],
                    s.name.clone(),
                )
            }
            RelicHolder::WildPlace(pl) => {
                let pname = place_name(db, Some(&pl)).unwrap_or_else(|| pl.clone());
                (
                    "place".to_owned(),
                    pl.clone(),
                    Some(pl),
                    None,
                    Vec::new(),
                    Vec::new(),
                    pname,
                )
            }
        };
    let p_name = place_name(db, place_id.as_deref());
    let title = match lang {
        Lang::Vi => format!("Cổ Bảo Tranh Đoạt: {item_name}"),
        Lang::Zh => format!("古宝现世：{item_name}"),
        Lang::En => format!("Contested Relic: {item_name}"),
    };
    let summary = match lang {
        Lang::Vi => format!(
            "Bảo vật bậc {grade} {item_name} hiện nằm trong tay {holder_label}, thu hút ánh nhìn giang hồ."
        ),
        Lang::Zh => format!("{grade}阶宝物「{item_name}」现归{holder_label}所执，引动各方觊觎。"),
        Lang::En => format!(
            "Grade-{grade} relic {item_name}, held by {holder_label}, draws covetous rivals."
        ),
    };
    Some(OpeningFlashpointDto {
        id: format!("fp_relic_{}", item.id),
        kind: "contested_relic".to_owned(),
        title,
        summary,
        primary_kind,
        primary_id,
        secondary_id: Some(item.id.clone()),
        place_id,
        place_name: p_name,
        sect_id,
        person_ids,
        sect_ids,
        year,
        season,
    })
}

fn build_brewing_schism_fp(
    year: i32,
    season: u32,
    lang: Lang,
    db: &WorldDb,
) -> Option<OpeningFlashpointDto> {
    // 1. Prefer an active high-stage or schism emergent drama arc with living leads.
    if let Some(w_arcs) = db.world.w_npc_arcs.as_ref()
        && let Some(list) = w_arcs
            .get("active")
            .and_then(Value::as_array)
            .filter(|a| !a.is_empty())
            .or_else(|| w_arcs.get("arcs").and_then(Value::as_array))
    {
        let mut best_arc: Option<(i64, String, String, &PersonRecord, Option<&PersonRecord>)> =
            None;
        for (idx, arc) in list.iter().enumerate() {
            if crate::views::map_snapshot::is_arc_closed(arc) {
                continue;
            }
            let fam = arc
                .get("family")
                .or_else(|| arc.get("variant_id"))
                .and_then(Value::as_str)
                .unwrap_or("sect_schism");
            let stage = arc.get("stage").and_then(Value::as_i64).unwrap_or(1);
            let read_lead = |k: &str| {
                extract_arc_role_pid(arc, k)
                    .and_then(|pid| db.people.get(pid))
                    .filter(|p| is_valid_living_non_census(p))
            };
            let Some(la) = read_lead("lead_a").or_else(|| read_lead("lead_b")) else {
                continue;
            };
            let lb = read_lead("lead_b").filter(|p| p.id != la.id);
            let fam_bonus = match fam {
                "sect_schism" => 30,
                "mentor_betrayal" | "blood_vendetta" => 20,
                "fallen_sect_revival" => 15,
                _ => 5,
            };
            let score = fam_bonus + stage * 10;
            let arc_id = arc
                .get("arc_id")
                .or_else(|| arc.get("id"))
                .and_then(Value::as_str)
                .map(str::to_owned)
                .unwrap_or_else(|| format!("arc_{idx}"));
            if best_arc.as_ref().is_none_or(|b| score > b.0) {
                best_arc = Some((score, arc_id, fam.to_owned(), la, lb));
            }
        }
        if let Some((_, arc_id, fam, la, lb)) = best_arc {
            let place_id = valid_place(db, la.location_id.as_deref())
                .or_else(|| valid_place(db, la.home_id.as_deref()));
            let p_name = place_name(db, place_id.as_deref());
            let mut person_ids = vec![la.id.clone()];
            if let Some(b) = lb {
                person_ids.push(b.id.clone());
            }
            let sect_id = valid_sect(db, la.sect_id.as_deref());
            let sect_ids = sect_id.iter().cloned().collect();
            let la_name = display_person_name(la);
            let lb_name = lb.map(display_person_name);
            let fam_lbl = fam.replace('_', " ");
            let title = match lang {
                Lang::Vi => format!("Nội Biến Âm Ỉ: {la_name}"),
                Lang::Zh => format!("暗流涌动：{la_name}"),
                Lang::En => format!("Brewing Schism: {la_name}"),
            };
            let summary = match (lb_name.as_deref(), lang) {
                (Some(bn), Lang::Vi) => {
                    format!("Biến cố {fam_lbl} giữa {la_name} và {bn} đang đến hồi căng thẳng.",)
                }
                (Some(bn), Lang::Zh) => {
                    format!("{la_name}与{bn}之间的「{fam_lbl}」正逐步走向爆发。")
                }
                (Some(bn), Lang::En) => {
                    format!("A brewing {fam_lbl} between {la_name} and {bn} threatens to erupt.",)
                }
                (None, Lang::Vi) => format!("{la_name} đang ở tâm điểm biến cố {fam_lbl}."),
                (None, Lang::Zh) => format!("{la_name}正处于「{fam_lbl}」风波中心。"),
                (None, Lang::En) => {
                    format!("{la_name} stands at the center of a brewing {fam_lbl}.")
                }
            };
            return Some(OpeningFlashpointDto {
                id: format!("fp_schism_{arc_id}"),
                kind: "brewing_schism".to_owned(),
                title,
                summary,
                primary_kind: "person".to_owned(),
                primary_id: la.id.clone(),
                secondary_id: lb.map(|b| b.id.clone()),
                place_id,
                place_name: p_name,
                sect_id,
                person_ids,
                sect_ids,
                year,
                season,
            });
        }
    }

    // 2. Fallback for Turn-1 Y1200 before arcs spawn: lowest-loyalty vassal or top elder rival.
    let mut vassals: Vec<(f64, SectId, &sim_data::SectRecord, String)> = db
        .sects
        .iter()
        .filter_map(|(sid, s)| {
            if !is_active_sect(s) {
                return None;
            }
            let lord_s = valid_sect(db, s.lord_id.as_deref())?;
            let lord_sid = lord_s.parse::<SectId>().ok()?;
            if lord_sid == sid || !db.sects.get(lord_sid).is_some_and(is_active_sect) {
                return None;
            }
            Some((s.loyalty.unwrap_or(75.0), sid, s, lord_s))
        })
        .collect();
    vassals.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.get().cmp(&b.1.get())));
    if let Some((loy, _, vs, lord_id_s)) = vassals.first() {
        let lord_id = Some(lord_id_s.clone());
        let lord_name = sect_name(db, lord_id.as_deref()).unwrap_or_else(|| "overlord".to_owned());
        let place_id = valid_place(db, vs.hq_place_id.as_deref());
        let p_name = place_name(db, place_id.as_deref());
        let mut person_ids = Vec::new();
        if let Some(lid) = vs.leader_id.as_deref()
            && lid
                .parse::<PersonId>()
                .ok()
                .and_then(|p| db.people.get(p))
                .is_some_and(|r| r.alive && !r.is_beast)
        {
            person_ids.push(lid.to_owned());
        }
        let sect_ids = vec![vs.id.clone(), lord_id_s.clone()];
        let loy_i = loy.round() as i32;
        let title = match lang {
            Lang::Vi => format!("Chư Hầu Bất Ổn: {}", vs.name),
            Lang::Zh => format!("附庸暗叛：{}", vs.name),
            Lang::En => format!("Brewing Schism: {}", vs.name),
        };
        let summary = match lang {
            Lang::Vi => format!(
                "{} (trung thành {loy_i}) đang rạn nứt với thượng tông {lord_name}.",
                vs.name
            ),
            Lang::Zh => format!("{}（忠诚{loy_i}）与上宗{lord_name}渐生嫌隙。", vs.name),
            Lang::En => format!(
                "Restless vassal {} (loyalty {loy_i}) strains under {lord_name}.",
                vs.name
            ),
        };
        return Some(OpeningFlashpointDto {
            id: format!("fp_schism_{}", vs.id),
            kind: "brewing_schism".to_owned(),
            title,
            summary,
            primary_kind: "sect".to_owned(),
            primary_id: vs.id.clone(),
            secondary_id: lord_id,
            place_id,
            place_name: p_name,
            sect_id: Some(vs.id.clone()),
            person_ids,
            sect_ids,
            year,
            season,
        });
    }

    // 3. Last fallback: strongest non-leader elder inside an active Great Sect.
    let mut active_sects: Vec<(SectId, &sim_data::SectRecord)> =
        db.sects.iter().filter(|(_, s)| is_active_sect(s)).collect();
    active_sects.sort_by_key(|(sid, _)| sid.get());
    for (sid, sect) in active_sects {
        let contender = db
            .by_sect(sid)
            .iter()
            .filter_map(|&pid| db.people.get(pid).map(|p| (pid, p)))
            .filter(|(_, p)| {
                is_valid_living_non_census(p) && sect.leader_id.as_deref() != Some(p.id.as_str())
            })
            .max_by(|a, b| {
                a.1.realm_index
                    .cmp(&b.1.realm_index)
                    .then_with(|| a.1.level.cmp(&b.1.level))
                    .then_with(|| b.0.get().cmp(&a.0.get()))
            })
            .map(|(_, p)| p);
        if let Some(elder) = contender {
            let elder_name = display_person_name(elder);
            let place_id = valid_place(db, elder.location_id.as_deref())
                .or_else(|| valid_place(db, sect.hq_place_id.as_deref()));
            let p_name = place_name(db, place_id.as_deref());
            let title = match lang {
                Lang::Vi => format!("Sóng Ngầm Nội Tông: {}", sect.name),
                Lang::Zh => format!("宗门暗流：{}", sect.name),
                Lang::En => format!("Brewing Schism: {}", sect.name),
            };
            let summary = match lang {
                Lang::Vi => format!(
                    "{elder_name} tích tụ uy vọng trong {}, đe dọa cục diện quyền lực hiện tại.",
                    sect.name
                ),
                Lang::Zh => format!("{elder_name}在{}内声望日隆，宗门格局暗潮涌动。", sect.name),
                Lang::En => format!(
                    "{elder_name} gathers influence within {}, challenging the current sect order.",
                    sect.name
                ),
            };
            return Some(OpeningFlashpointDto {
                id: format!("fp_schism_{}_{}", sect.id, elder.id),
                kind: "brewing_schism".to_owned(),
                title,
                summary,
                primary_kind: "person".to_owned(),
                primary_id: elder.id.clone(),
                secondary_id: valid_person(db, sect.leader_id.as_deref()),
                place_id,
                place_name: p_name,
                sect_id: Some(sect.id.clone()),
                person_ids: vec![elder.id.clone()],
                sect_ids: vec![sect.id.clone()],
                year,
                season,
            });
        }
    }
    None
}

/// Emits 3–4 curated high-signal continental Turn-1 / load opening flashpoints for Observer Mode
/// (`T-078`, `RC-W4R4-06`). Returns an empty list whenever `!observer_mode` so Mortal Fog of War
/// is never breached even when called without a `SessionState`.
#[must_use]
pub(super) fn collect_opening_flashpoints(
    year: i32,
    season: u32,
    lang: Lang,
    db: &WorldDb,
    observer_mode: bool,
) -> Vec<OpeningFlashpointDto> {
    if !observer_mode {
        return Vec::new();
    }
    let mut out = Vec::with_capacity(4);
    if let Some(fp) = build_border_dispute_fp(year, season, lang, db) {
        out.push(fp);
    }
    if let Some(fp) = build_prodigy_breakthrough_fp(year, season, lang, db) {
        out.push(fp);
    }
    if let Some(fp) = build_contested_relic_fp(year, season, lang, db) {
        out.push(fp);
    }
    if let Some(fp) = build_brewing_schism_fp(year, season, lang, db) {
        out.push(fp);
    }
    out
}
