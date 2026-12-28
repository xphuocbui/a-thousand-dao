//! Portrait catalog loading and deterministic portrait path resolution split from
//! `views/mod.rs` (`<= 780` LOC, `RC505-P2-15`, `RC505-P3-07`, `RC505-P3-11`).

use std::sync::OnceLock;

use serde_json::Value;
use sim_core::{OrdMap, SectId, fnv1a_32_str};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::WorldDb;

const PORTRAITS_JSON: &str = include_str!("../../../../../assets/portraits/portraits.json");

const VERIFIED_BEAST_PORTRAITS: &[&str] = &[
    "bach_ho_vuong",
    "bich_lam_dieu",
    "family_cattle_turtle",
    "family_crane_raptor",
    "family_lynx_tiger",
    "family_sable_marten",
    "family_seal_aquatic",
    "family_spirit_bird",
    "family_spirit_steed",
    "family_wolf_hound",
    "han_suong_lang",
    "huyen_bang_quy",
    "loi_van_ky",
    "thanh_phong_bang",
    "thuong_hai_giao",
    "xich_diem_loan",
];

struct PortraitCatalog {
    types: Vec<String>,
    cast: OrdMap<String, ()>,
    tribulation: OrdMap<String, ()>,
}

fn portrait_catalog() -> &'static PortraitCatalog {
    static CAT: OnceLock<PortraitCatalog> = OnceLock::new();
    CAT.get_or_init(|| {
        let mut types = Vec::new();
        let mut cast = OrdMap::new();
        let mut tribulation = OrdMap::new();
        if let Ok(val) = serde_json::from_str::<Value>(PORTRAITS_JSON) {
            if let Some(arr) = val.get("type").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        types.push(s.to_owned());
                    }
                }
            }
            if let Some(arr) = val.get("cast").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        cast.insert(s.to_owned(), ());
                    }
                }
            }
            if let Some(arr) = val.get("tribulation").and_then(Value::as_array) {
                for v in arr {
                    if let Some(s) = v.as_str()
                        && !s.is_empty()
                    {
                        tribulation.insert(s.to_owned(), ());
                    }
                }
            }
        }
        PortraitCatalog {
            types,
            cast,
            tribulation,
        }
    })
}

/// Resolves a deterministic, verified portrait asset path under `assets/portraits/`.
///
/// Mirrors `portrait_picker.gd`: explicit verified path -> cast painting (aging phase aware) ->
/// beast painting -> `type` cascade (`sex_look_dress_tier_variant`). Every returned path is
/// verified against `assets/portraits/portraits.json` or the verified beast set.
#[must_use]
pub fn resolve_portrait_path(person: &PersonRecord, db: &WorldDb) -> Option<String> {
    resolve_portrait_path_with_data(person, db, None)
}

/// Returns `true` when `key` is a verified entry in `assets/portraits/portraits.json`'s `type` list.
#[must_use]
pub(crate) fn is_verified_type_portrait_key(key: &str) -> bool {
    let clean = key.trim();
    !clean.is_empty()
        && !clean.contains('/')
        && !clean.contains('\\')
        && !clean.contains("..")
        && portrait_catalog().types.iter().any(|k| k == clean)
}

/// Returns `true` when `key` matches one of the 16 verified spirit beast portrait/boss keys.
#[must_use]
pub(crate) fn is_verified_beast_portrait_key(key: &str) -> bool {
    VERIFIED_BEAST_PORTRAITS.contains(&key.trim())
}

/// Resolves a deterministic, verified portrait asset path using realm lifespans from `gd`
/// and authored cast `base_stage` / `visual_age_band` / `born` (`portrait_picker.gd:24-85`).
#[must_use]
pub fn resolve_portrait_path_with_data(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<String> {
    let cat = portrait_catalog();

    // 1. Honor existing explicit portrait_path only when verified inside our catalog.
    if let Some(raw) = person.portrait_path.as_deref() {
        let norm = raw.trim().trim_start_matches("res://");
        if let Some(verified) = verify_portrait_rel_path(norm, cat) {
            return Some(verified);
        }
    }

    // 2. Spirit beast portraits.
    if person.is_beast {
        let key = person.species.as_deref().unwrap_or("").trim();
        if VERIFIED_BEAST_PORTRAITS.contains(&key) {
            return Some(format!("assets/portraits/beasts/{key}.webp"));
        }
        let fold = key.to_ascii_lowercase();
        let picked = if fold.contains("tiger") || fold.contains("lynx") || fold.contains("ho") {
            "family_lynx_tiger"
        } else if fold.contains("bird") || fold.contains("loan") || fold.contains("dieu") {
            "family_spirit_bird"
        } else if fold.contains("crane") || fold.contains("bang") || fold.contains("raptor") {
            "family_crane_raptor"
        } else if fold.contains("turtle") || fold.contains("quy") || fold.contains("cattle") {
            "family_cattle_turtle"
        } else if fold.contains("seal") || fold.contains("giao") || fold.contains("aquatic") {
            "family_seal_aquatic"
        } else if fold.contains("steed") || fold.contains("horse") || fold.contains("ky") {
            "family_spirit_steed"
        } else if fold.contains("marten") || fold.contains("sable") {
            "family_sable_marten"
        } else {
            "family_wolf_hound"
        };
        return Some(format!("assets/portraits/beasts/{picked}.webp"));
    }

    // 3. Authored cast portrait with aging stage variant (`__p2` only; `*__p1.webp` is stripped
    // from packaged Desktop builds per `IC-W16-M4-03`, `RC16-5C-20`).
    if let Some(cast_key) = person
        .cast_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let base_stage = portrait_cast_base_stage(person, gd);
        let stage = base_stage.max(portrait_age_stage(person, gd));
        if stage <= base_stage {
            return cat
                .cast
                .contains_key(cast_key)
                .then(|| format!("assets/portraits/cast/{cast_key}.webp"));
        }
        if stage >= 2 {
            let p2 = format!("{cast_key}__p2");
            if cat.cast.contains_key(&p2) {
                return Some(format!("assets/portraits/cast/{p2}.webp"));
            }
        }
        if cat.cast.contains_key(cast_key) {
            return Some(format!("assets/portraits/cast/{cast_key}.webp"));
        }
        // Per v1 portrait_picker.gd:60, a named cast character never wears a generic face.
        return None;
    }

    // 4. Deterministic generic type portrait cascade matching v1 `portrait_picker.gd`.
    if cat.types.is_empty() {
        return None;
    }
    let sex = match person
        .gender
        .as_deref()
        .map(|s| s.trim().to_ascii_lowercase())
        .as_deref()
    {
        Some("f" | "female" | "nu" | "nữ") => "f",
        Some("m" | "male" | "nam") => "m",
        _ => {
            if fnv1a_32_str(&format!("{}:sex", person.id)).is_multiple_of(2) {
                "m"
            } else {
                "f"
            }
        }
    };
    let look = match portrait_age_stage(person, gd) {
        0 => "youth",
        2 => "elder",
        _ => "prime",
    };
    let tier = if person.realm_index >= 2 {
        "high"
    } else {
        "low"
    };
    let dress = portrait_dress_slug(person, db);
    let prefixes = [
        format!("{sex}_{look}_{dress}_{tier}_"),
        format!("{sex}_{look}_loose_{tier}_"),
        format!("{sex}_{look}_"),
        format!("{sex}_"),
    ];
    let h = fnv1a_32_str(&person.id) as usize;
    for prefix in &prefixes {
        let hits: Vec<&str> = cat
            .types
            .iter()
            .filter(|k| k.starts_with(prefix.as_str()))
            .map(String::as_str)
            .collect();
        if !hits.is_empty() {
            return Some(format!(
                "assets/portraits/type/{}.webp",
                hits[h % hits.len()]
            ));
        }
    }
    Some(format!(
        "assets/portraits/type/{}.webp",
        cat.types[h % cat.types.len()]
    ))
}

fn verify_portrait_rel_path(norm: &str, cat: &PortraitCatalog) -> Option<String> {
    let rest = norm.strip_prefix("assets/portraits/")?;
    let stem = rest.strip_suffix(".webp")?;
    if let Some(key) = stem.strip_prefix("beasts/") {
        return VERIFIED_BEAST_PORTRAITS
            .contains(&key)
            .then(|| format!("assets/portraits/beasts/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("cast/") {
        if let Some(base_key) = key.strip_suffix("__p1") {
            return cat
                .cast
                .contains_key(base_key)
                .then(|| format!("assets/portraits/cast/{base_key}.webp"));
        }
        return cat
            .cast
            .contains_key(key)
            .then(|| format!("assets/portraits/cast/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("tribulation/") {
        return cat
            .tribulation
            .contains_key(key)
            .then(|| format!("assets/portraits/tribulation/{key}.webp"));
    }
    if let Some(key) = stem.strip_prefix("type/") {
        return cat
            .types
            .iter()
            .any(|k| k == key)
            .then(|| format!("assets/portraits/type/{key}.webp"));
    }
    None
}

/// Exact v1 `query_common.gd` `CANON_OLD_CAST` list (108 cast keys whose P0 portrait is canonically elderly, `RC5C-P2-03`).
const CANON_OLD_CAST: &[&str] = &[
    "mac_quy_khu",
    "thoi_khinh_hong",
    "ngu_tran_bac",
    "lu_tan_ha",
    "bo_toa_tuyet",
    "bo_tan_chieu",
    "ha_thinh_tung",
    "su_ngung_mac",
    "tong_toa_van",
    "uy_dan_duong",
    "phi_thoa_y",
    "thai_le_tuyet",
    "chung_tan_huong",
    "nhiem_thanh_lam",
    "diem_tu_to",
    "dong_hong_lo",
    "mai_le_tuyen",
    "tuong_bach_luyen",
    "ham_tan_chung",
    "khau_thien_tu",
    "lang_mac_khanh",
    "mai_thu_dien",
    "mao_khai_dan",
    "phung_xich_kim",
    "quy_thu_luy",
    "ta_cuu_duong",
    "tieu_thua_am",
    "tuong_lau_thanh",
    "can_tung_han",
    "ha_tinh_can",
    "phan_co_dang",
    "ta_thanh_thuoc",
    "muc_tiem_uyen",
    "bang_lanh_toi",
    "bao_nham_tinh",
    "bao_thu_xuong",
    "boc_tram_chu",
    "cat_chau_nuong",
    "cu_thuy_bach",
    "duong_kho_chi",
    "tiet_han_mai",
    "uong_muc_dich",
    "quan_hoai_son",
    "diem_hai_tao",
    "kien_muc_hai",
    "tong_thoi_kim",
    "boc_thu_chung",
    "khong_duong_quy",
    "quach_tiep_van",
    "su_truong_ngam",
    "tat_hanh_vu",
    "tram_tich_duong",
    "co_da_lan",
    "tham_bac_than",
    "le_tieu_hon",
    "do_tinh_ha",
    "hang_da_boi",
    "nhiep_co_tan",
    "tan_thien_ly",
    "nhac_hoa_bi",
    "khong_da_hanh",
    "tra_ham_tuyen",
    "luc_ke_dien",
    "ngo_bat_tan",
    "tu_binh_quyen",
    "giai_bach_bo",
    "khuyet_van_ha",
    "nham_do_han",
    "on_trong_luong",
    "phi_nhan_tam",
    "pho_am_huong",
    "tang_mong_kien",
    "thoi_duong_giac",
    "bao_te_hai",
    "kha_thuy_cung",
    "lang_dap_tuyet",
    "pham_thu_dien",
    "tang_bach_thong",
    "uc_diep_thanh",
    "lu_doc_dieu",
    "quan_vu_thanh",
    "bac_hai_am",
    "cu_luc_truc",
    "diep_to_quyen",
    "doan_thanh_lang",
    "hau_bach_chu",
    "hinh_thu_tinh",
    "khoai_thiet_ung",
    "la_trac_thach",
    "luc_thanh_sam",
    "nhiep_co_dang",
    "nhiep_tan_sa",
    "on_thu_dang",
    "su_hoanh_duc",
    "ta_khac_thach",
    "thien_thua_cu",
    "tu_khong_hac_nien",
    "ve_van_co",
    "yen_hoi_do",
    "yen_thu_hong",
    "nghieu_vong_kinh",
    "bo_hanh_lam",
    "diem_lac_nhan",
    "do_suong_nhi",
    "hinh_trong_son",
    "ho_truong_pham",
    "sai_mo_kiem",
    "thieu_ngan_hong",
];

fn is_canon_old_cast(cast_key: &str) -> bool {
    CANON_OLD_CAST.contains(&cast_key)
}

fn portrait_cast_base_stage(person: &PersonRecord, gd: Option<&GameData>) -> u8 {
    if let Some(raw) = person
        .extras
        .get("base_stage")
        .or_else(|| person.extras.get("portrait_base_stage"))
        .and_then(Value::as_i64)
    {
        return raw.clamp(0, 2) as u8;
    }
    let cast_key = person
        .cast_key
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    if let Some(ck) = cast_key
        && is_canon_old_cast(ck)
    {
        return 2;
    }
    let band = person
        .visual_age_band
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .extras
                .get("visual_age_band")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        });
    if let Some(b) = band {
        match b.to_ascii_lowercase().as_str() {
            "elderly" | "elder" | "old" => return 2,
            "mature" | "prime" | "middle" => return 1,
            "young" | "youth" => return 0,
            _ => {}
        }
    }
    let ref_year = gd
        .map(|d| i64::from(d.world_history.start_year))
        .filter(|&y| y > 0)
        .unwrap_or(1200);
    if let Some(born_y) = person
        .born_year
        .or_else(|| person.extras.get("born_year").and_then(Value::as_i64))
        .filter(|&y| y > 0)
    {
        return if (ref_year - born_y) < 24 { 0 } else { 1 };
    }
    if let (Some(data), Some(ck)) = (gd, cast_key)
        && let Some(h) = data.world_history.people.get_by_key(ck)
    {
        if let Some(raw) = h
            .extra
            .get("base_stage")
            .or_else(|| h.extra.get("portrait_base_stage"))
            .and_then(DataVal::as_i64)
        {
            return raw.clamp(0, 2) as u8;
        }
        if h.extra.get("aged_old").and_then(DataVal::as_bool) == Some(true) {
            return 2;
        }
        if let Some(band) = h.extra.get("visual_age_band").and_then(DataVal::as_str) {
            match band.trim().to_ascii_lowercase().as_str() {
                "elderly" | "elder" | "old" => return 2,
                "mature" | "prime" | "middle" => return 1,
                "young" | "youth" => return 0,
                _ => {}
            }
        }
        if h.born > 0 {
            return if (ref_year - i64::from(h.born)) < 24 {
                0
            } else {
                1
            };
        }
    }
    0
}

fn portrait_age_stage(person: &PersonRecord, gd: Option<&GameData>) -> u8 {
    let band = person
        .visual_age_band
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            person
                .extras
                .get("visual_age_band")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        });
    if person.aged_old
        || band
            .is_some_and(|b| matches!(b.to_ascii_lowercase().as_str(), "elderly" | "elder" | "old"))
        || person
            .cast_key
            .as_deref()
            .map(str::trim)
            .is_some_and(is_canon_old_cast)
    {
        return 2;
    }
    let r_idx = person.realm_index.max(0) as usize;
    let base_lifespan = person
        .extras
        .get("lifespan")
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
        .or_else(|| {
            gd.and_then(|d| d.realms.iter().nth(r_idx))
                .map(|(_, _, rm)| rm.lifespan as f64)
                .filter(|&v| v > 0.0)
        })
        .unwrap_or(match r_idx {
            0 => 120.0,
            1 => 200.0,
            2 => 350.0,
            3 => 600.0,
            _ => 1200.0,
        });
    let lifespan_est = (base_lifespan + person.lifespan_bonus).max(1.0);
    if person.age / lifespan_est >= 0.92 {
        return 2;
    }
    if person.age < 24.0 { 0 } else { 1 }
}

fn portrait_dress_slug(person: &PersonRecord, db: &WorldDb) -> &'static str {
    let Some(sid) = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<SectId>().ok())
    else {
        return "loose";
    };
    let Some(sect) = db.sects.get(sid) else {
        return "loose";
    };
    match sect.key.as_str() {
        "bang_tam" => "bang_tam",
        "lac_ha" => "lac_ha",
        "phuong_minh" => "phuong_minh",
        "thien_xu" => "thien_xu",
        "thinh_vu" => "thinh_vu",
        "thuy_vi" => "thuy_vi",
        "tung_dao" => "tung_dao",
        _ => match sect.alignment.as_deref().unwrap_or("trung") {
            "chinh" => "minor_chinh",
            "ma" => "minor_ma",
            _ => "minor_trung",
        },
    }
}
