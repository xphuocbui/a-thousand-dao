//! Configuration parsing and defaults for the seasonal Sect Treasury catalog (`IC-M2-07`).

use sim_core::OrdMap;
use sim_data::{DataVal, GameData};

#[derive(Debug, Clone)]
pub(super) struct CleansingPillSpec {
    pub(super) id: String,
    pub(super) min_institutions: i64,
    pub(super) qty: u32,
    pub(super) quality: i64,
}

#[derive(Debug, Clone)]
pub(super) struct BreakthroughSubSpec {
    pub(super) herb_id: String,
    pub(super) age: f64,
    pub(super) min_institutions: i64,
}

#[derive(Debug, Clone)]
pub(super) struct TreasuryCatalogCfg {
    pub(super) slot_min: i64,
    pub(super) slot_max: i64,
    pub(super) stone_share: f64,
    pub(super) raw_stone_share: f64,
    pub(super) contrib_share: f64,
    pub(super) min_stone_cost: i64,
    pub(super) min_contrib_cost: i64,
    pub(super) cleansing_pills: Vec<CleansingPillSpec>,
    pub(super) breakthrough_sub_ingredients: Vec<BreakthroughSubSpec>,
    pub(super) element_purity_pills: OrdMap<String, String>,
}

impl Default for TreasuryCatalogCfg {
    fn default() -> Self {
        let mut ep = OrdMap::new();
        ep.insert("kim".to_owned(), "canh_kim_tinh_can_dan".to_owned());
        ep.insert("moc".to_owned(), "thanh_moc_tinh_can_dan".to_owned());
        ep.insert("thuy".to_owned(), "huyen_thuy_tinh_can_dan".to_owned());
        ep.insert("hoa".to_owned(), "xich_diem_tinh_can_dan".to_owned());
        ep.insert("tho".to_owned(), "hau_tho_tinh_can_dan".to_owned());
        Self {
            slot_min: 3,
            slot_max: 6,
            stone_share: 0.85,
            raw_stone_share: 0.95,
            contrib_share: 0.35,
            min_stone_cost: 10,
            min_contrib_cost: 15,
            cleansing_pills: vec![
                CleansingPillSpec {
                    id: "thanh_doc_dan".to_owned(),
                    min_institutions: 0,
                    qty: 2,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "tinh_tam_dan".to_owned(),
                    min_institutions: 1,
                    qty: 1,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "tay_mach_dan".to_owned(),
                    min_institutions: 1,
                    qty: 1,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "tay_tuy_dan".to_owned(),
                    min_institutions: 2,
                    qty: 1,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "tuyet_lien_giai_doc_dan".to_owned(),
                    min_institutions: 3,
                    qty: 1,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "bang_tam_ngung_than_dan".to_owned(),
                    min_institutions: 4,
                    qty: 1,
                    quality: 1,
                },
                CleansingPillSpec {
                    id: "thanh_hu_tinh_tran_dan".to_owned(),
                    min_institutions: 5,
                    qty: 1,
                    quality: 1,
                },
            ],
            breakthrough_sub_ingredients: vec![
                BreakthroughSubSpec {
                    herb_id: "hoa_linh_chi".to_owned(),
                    age: 8.0,
                    min_institutions: 0,
                },
                BreakthroughSubSpec {
                    herb_id: "bach_kim_hoa".to_owned(),
                    age: 10.0,
                    min_institutions: 1,
                },
                BreakthroughSubSpec {
                    herb_id: "xich_huyet_dang".to_owned(),
                    age: 24.0,
                    min_institutions: 2,
                },
                BreakthroughSubSpec {
                    herb_id: "bang_tam_thao".to_owned(),
                    age: 35.0,
                    min_institutions: 3,
                },
            ],
            element_purity_pills: ep,
        }
    }
}

impl TreasuryCatalogCfg {
    pub(super) fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        let Some(raw) = gd
            .sects_members
            .config
            .get("economy")
            .and_then(|e| e.get("treasury_catalog"))
        else {
            return cfg;
        };
        if let Some(v) = raw.get("slot_min").and_then(DataVal::as_i64) {
            cfg.slot_min = v;
        }
        if let Some(v) = raw.get("slot_max").and_then(DataVal::as_i64) {
            cfg.slot_max = v;
        }
        if let Some(v) = raw.get("stone_share").and_then(DataVal::as_f64) {
            cfg.stone_share = v;
        }
        if let Some(v) = raw.get("raw_stone_share").and_then(DataVal::as_f64) {
            cfg.raw_stone_share = v;
        }
        if let Some(v) = raw.get("contrib_share").and_then(DataVal::as_f64) {
            cfg.contrib_share = v;
        }
        if let Some(v) = raw.get("min_stone_cost").and_then(DataVal::as_i64) {
            cfg.min_stone_cost = v;
        }
        if let Some(v) = raw.get("min_contrib_cost").and_then(DataVal::as_i64) {
            cfg.min_contrib_cost = v;
        }
        if let Some(DataVal::List(list)) = raw.get("cleansing_pills") {
            let mut pills = Vec::new();
            for item in list {
                let id = item.get("id").and_then(DataVal::as_str).unwrap_or("");
                if id.is_empty() {
                    continue;
                }
                pills.push(CleansingPillSpec {
                    id: id.to_owned(),
                    min_institutions: item
                        .get("min_institutions")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0),
                    qty: item
                        .get("qty")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1)
                        .max(1) as u32,
                    quality: item
                        .get("quality")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1)
                        .clamp(0, 3),
                });
            }
            cfg.cleansing_pills = pills;
        }
        if let Some(DataVal::List(list)) = raw.get("breakthrough_sub_ingredients") {
            let mut subs = Vec::new();
            for item in list {
                let herb_id = item.get("herb_id").and_then(DataVal::as_str).unwrap_or("");
                if herb_id.is_empty() {
                    continue;
                }
                subs.push(BreakthroughSubSpec {
                    herb_id: herb_id.to_owned(),
                    age: item.get("age").and_then(DataVal::as_f64).unwrap_or(10.0),
                    min_institutions: item
                        .get("min_institutions")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0),
                });
            }
            cfg.breakthrough_sub_ingredients = subs;
        }
        if let Some(DataVal::Map(m)) = raw.get("element_purity_pills") {
            let mut ep = OrdMap::new();
            for (k, v) in m.iter() {
                if let Some(s) = v.as_str() {
                    ep.insert(k.clone(), s.to_owned());
                }
            }
            cfg.element_purity_pills = ep;
        }
        cfg
    }
}
