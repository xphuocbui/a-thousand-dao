//! Pre-life Continue-heir achievement baseline capture split from `story_life.rs`.

use serde_json::{Value, json};

const CANONICAL_HEIR_SKILLS: [&str; 6] = [
    "dan_dao",
    "luyen_khi",
    "phu_luc",
    "tran_phap",
    "linh_thuc",
    "ngu_thu",
];

/// Captures the flat pre-life Continue-heir achievement baseline snapshot matching
/// v1 `game_session.gd:13765-13811` and `views/lifecycle_achievements.rs`.
pub(super) fn capture_heir_achievement_baselines(
    db: &sim_state::WorldDb,
    gd: Option<&sim_data::GameData>,
    heir_pid: sim_core::PersonId,
    inherited_abode_grade: i64,
) -> Vec<(String, Value)> {
    let Some(p) = db.people.get(heir_pid) else {
        return Vec::new();
    };
    let mut out = Vec::with_capacity(16);
    for sk in CANONICAL_HEIR_SKILLS {
        let lv = p
            .skills
            .as_ref()
            .and_then(|m| m.get(sk))
            .map_or(0_i64, |e| e.level);
        out.push((format!("skill:{sk}"), json!(lv)));
    }
    if let Some(skills) = p.skills.as_ref() {
        for (sk, entry) in skills.iter() {
            if !CANONICAL_HEIR_SKILLS.contains(&sk.as_str()) {
                out.push((format!("skill:{sk}"), json!(entry.level)));
            }
        }
    }

    let mut lv_max = 0_i64;
    if let Some(obj) = p.formations.as_ref().and_then(Value::as_object) {
        for v in obj.values() {
            let lv = v
                .as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
                .unwrap_or(0);
            lv_max = lv_max.max(lv);
        }
    }
    for d in &p.known_diagrams {
        if let Some(lv) = d.get("level").and_then(Value::as_i64) {
            lv_max = lv_max.max(lv);
        }
    }
    out.push(("max_formation_level".to_owned(), json!(lv_max)));

    let owned_beasts = db
        .living()
        .iter()
        .filter(|&&id| {
            db.people
                .get(id)
                .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p.id.as_str()))
        })
        .count();
    out.push(("beasts".to_owned(), json!(owned_beasts)));

    let colonies = p
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    out.push(("insect_colonies".to_owned(), json!(colonies)));

    let variants = crate::views::extract_root_state(p).variants.len();
    out.push(("variants".to_owned(), json!(variants)));
    out.push(("age".to_owned(), json!(p.age.max(0.0))));

    let unique_nodes: std::collections::BTreeSet<u32> = p.tree_nodes.iter().copied().collect();
    out.push(("dao_do_nodes".to_owned(), json!(unique_nodes.len())));

    let ks_count = gd.map_or(0_usize, |d| {
        let ks_ids: std::collections::BTreeSet<u32> = d
            .dao_do_map
            .nodes
            .iter()
            .filter(|nd| nd.kind == "keystone")
            .map(|nd| nd.id)
            .collect();
        unique_nodes
            .iter()
            .filter(|nid| ks_ids.contains(nid))
            .count()
    });
    out.push(("dao_do_keystones".to_owned(), json!(ks_count)));

    let place_owned_grade = p
        .home_id
        .as_deref()
        .and_then(|hid| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", hid))
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(Value::as_object)
        .filter(|ab| ab.get("owner").and_then(Value::as_str) == Some(p.id.as_str()))
        .and_then(|ab| ab.get("grade"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let abode_grade = p
        .abode_grade
        .unwrap_or(0)
        .max(place_owned_grade)
        .max(inherited_abode_grade);
    out.push(("abode_grade".to_owned(), json!(abode_grade)));

    let vd_rank = gd.map_or(0_i64, |d| compute_heir_van_dinh_rank(db, d, p));
    out.push(("van_dinh_rank".to_owned(), json!(vd_rank)));
    out
}

fn compute_heir_van_dinh_rank(
    db: &sim_state::WorldDb,
    gd: &sim_data::GameData,
    p: &sim_data::PersonRecord,
) -> i64 {
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let top_realms: Vec<i64> = gd
        .combat_rankings
        .config
        .get("top_realms")
        .and_then(sim_data::DataVal::as_list)
        .map(|l| l.iter().filter_map(sim_data::DataVal::as_i64).collect())
        .filter(|v: &Vec<i64>| !v.is_empty())
        .unwrap_or_else(|| vec![max_r]);
    if !p.alive || p.is_beast || !top_realms.contains(&p.realm_index) {
        return 0;
    }
    let Some(me_rec) = db.ratings.get(&p.id) else {
        return 0;
    };
    if me_rec.state.as_deref() != Some("rated") {
        return 0;
    }
    let Some(my_rating) = me_rec.base.map(|b| b + me_rec.offset.unwrap_or(0.0)) else {
        return 0;
    };
    let my_n = me_rec.n.unwrap_or(0);
    let my_age = p.age;
    let my_num = p.parsed_id();
    let mut rank = 1_i64;
    for &id in db.living() {
        let Some(o) = db.people.get(id) else {
            continue;
        };
        if !o.alive || o.is_beast || o.is_player || o.id == p.id {
            continue;
        }
        if !top_realms.contains(&o.realm_index) {
            continue;
        }
        let Some(orec) = db.ratings.get(&o.id) else {
            continue;
        };
        if orec.state.as_deref() != Some("rated") {
            continue;
        }
        let Some(other_rating) = orec.base.map(|b| b + orec.offset.unwrap_or(0.0)) else {
            continue;
        };
        let other_n = orec.n.unwrap_or(0);
        let beats_me = if (other_rating - my_rating).abs() > f64::EPSILON {
            other_rating > my_rating
        } else if other_n != my_n {
            other_n > my_n
        } else if (o.age - my_age).abs() > f64::EPSILON {
            o.age > my_age
        } else if let Some(mn) = my_num {
            id.cmp_numeric(mn) == std::cmp::Ordering::Less
        } else {
            o.id < p.id
        };
        if beats_me {
            rank += 1;
        }
    }
    rank
}
