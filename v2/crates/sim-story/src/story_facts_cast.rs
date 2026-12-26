//! Shared authored elder cast keys (`108` entries) for `story_facts::is_elderly_visage`
//! and `cast_life::marriages` (`RC15-4A-P2-04`, extracted so `story_facts.rs` stays `<= 780` LOC).

/// Canon elderly cast keys whose visual age band is elderly even below `0.92 * realm_lifespan`
/// (matches v1 `query_common.gd:376-378` / `cast_life_engine.gd`).
pub const CANON_OLD_CAST: &[&str] = &[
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

/// Resolves the main herb IDs of every `effect.type == "breakthrough"` pill recipe
/// (highest `qty * min_age`), falling back to the 4 canonical live breakthrough main herbs.
#[must_use]
pub fn breakthrough_main_herbs(rules: &sim_data::GameData) -> Vec<String> {
    let mut out = Vec::new();
    for (_, _, rec) in rules.items_recipes.recipes.iter() {
        if rec.effect.get("type").and_then(sim_data::DataVal::as_str) != Some("breakthrough") {
            continue;
        }
        let mut best: Option<(f64, String)> = None;
        for ing in &rec.ingredients {
            if !ing.extra.contains_key("herb") {
                continue;
            }
            let Some(h) = ing
                .extra
                .get("herb")
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let min_age = ing
                .extra
                .get("min_age")
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(0.0);
            let qty = ing
                .extra
                .get("qty")
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(1.0);
            let score = qty * min_age;
            if best.as_ref().is_none_or(|b| score > b.0) {
                best = Some((score, h.to_owned()));
            }
        }
        if let Some((_, h)) = best
            && !out.contains(&h)
        {
            out.push(h);
        }
    }
    if out.is_empty() {
        for fallback in [
            "hoang_tinh_sam",
            "kim_tuy_qua",
            "anh_tam_lien",
            "hoa_than_qua",
        ] {
            out.push(fallback.to_owned());
        }
    }
    out
}
