//! Static affinity tables, sect signatures, and special effect constants for the 301-Way catalog.
//! Ported verbatim from `src/gameplay/dao/dao_way.gd`.

/// Default maximum unlocked Dao Ways before *The Avatar Walks*.
pub const BASE_MAX_WAYS: usize = 4;
/// Maximum unlocked Dao Ways after *The Avatar Walks*.
pub const AVATAR_MAX_WAYS: usize = 5;
/// Canonical Way ID granting the 5th Dao slot.
pub const AVATAR_WAY_ID: &str = "phan_than";
/// Effect name granting the 5th Dao slot.
pub const AVATAR_CAPSTONE_EFFECT: &str = "The Avatar Walks";
/// Glimpse slot key for the Avatar's 5th Dao.
pub const AVATAR_GLIMPSE_KEY: &str = "avatar";
/// Stat multiplier applied to the Avatar's 5th Way (`0.5`).
pub const AVATAR_STAT_SCALE: f64 = 0.5;
/// Effect name allowing 2 guard conditions per art/talisman.
pub const TWO_GUARDS_EFFECT: &str = "Every Move Was Planned";
/// Effect name adding `+1` Way to every glimpse offer.
pub const INNATE_UNDERSTANDING_EFFECT: &str = "Innate Understanding";
/// Effects handled directly in rules rather than combat-effect JSON scripts.
pub const GDSCRIPT_HANDLED_EFFECTS: [&str; 3] = [
    AVATAR_CAPSTONE_EFFECT,
    TWO_GUARDS_EFFECT,
    INNATE_UNDERSTANDING_EFFECT,
];
/// Default dynamic affinity boost when a caller supplies `focus_category`.
pub const DEFAULT_FOCUS_CATEGORY_WEIGHT: f64 = 4.0;
/// Top-band candidate cap for Slot-1 dynamic 301-Way build-affinity draw.
pub const DYNAMIC_AFFINITY_TOP_BAND: usize = 12;
/// Default multiplier applied to Dao Do node respec cost for within-Way respec.
pub const DEFAULT_WAY_RESPEC_MULT: u32 = 2;

/// Curated sect signature Ways for the 1-slot Sect Signature glimpse draw (17 sects).
pub const SECT_SIGNATURE_WAYS: [(&str, &[&str]); 17] = [
    (
        "thien_xu",
        &["tran_array", "tinh_tu", "kiem", "bat_quai", "thien_co"],
    ),
    ("tung_dao", &["moc", "dan", "an_tinh", "tieu_dao", "thu"]),
    (
        "lac_ha",
        &["kiem", "hoa", "quang", "nhat_duong", "thien_dao"],
    ),
    ("thinh_vu", &["thuy", "phong", "kiem", "am", "am_khi"]),
    ("bang_tam", &["bang", "thuy", "kiem", "tam", "chan_nga"]),
    ("thuy_vi", &["moc", "dan", "doc", "thu", "duong_sinh"]),
    (
        "phuong_minh",
        &["hoa", "phung_hoa", "quang", "dan", "nhat_duong"],
    ),
    ("hong_lo", &["ky_craft", "hoa", "kim", "dan"]),
    ("da_quang", &["am", "quang", "am_khi", "kiem"]),
    ("thien_bao", &["ky_craft", "can_khon", "dan", "tran_array"]),
    ("thai_chi", &["moc", "dan", "doc", "an_tinh"]),
    ("van_hac", &["tho", "thuan_bash", "kiem", "chan_nga"]),
    ("cung_tinh", &["tinh_tu", "menh", "bat_quai", "thien_co"]),
    ("phat_y", &["quang", "bo_de", "tam", "an_tinh"]),
    ("cuu_cao", &["phong", "kiem", "tieu_dao", "thien_co"]),
    ("ham_nguyet", &["thuy", "am", "bang", "tam"]),
    ("lang_dao", &["thuy", "kiem", "tieu_dao", "thuong"]),
];

/// Generic sect fallback signature Ways.
pub const GENERIC_SECT_SIGNATURE_WAYS: [&str; 6] =
    ["tran_array", "kiem", "dan", "su", "hieu", "tam"];
/// Rogue / clan fallback signature Ways.
pub const ROGUE_SIGNATURE_WAYS: [&str; 5] = ["tieu_dao", "an_dat", "ky_craft", "thau", "hong_tran"];

/// Returns curated affinity Ways for an element/tag slug.
#[must_use]
pub fn affinity_tag_ways(tag: &str) -> &'static [&'static str] {
    match tag {
        "kim" | "metal" => &["kim", "kiem", "ky_craft", "am_khi", "thuong"],
        "moc" | "wood" => &["moc", "dan", "doc", "duong_sinh", "thu"],
        "thuy" | "water" => &["thuy", "bang", "bich_thuy", "tam", "an_tinh"],
        "hoa" | "fire" => &["hoa", "phung_hoa", "dan", "nhat_duong", "ky_craft"],
        "tho" | "earth" => &["tho", "thuan_bash", "chan_quake", "kien_abode", "an_dat"],
        "bang" | "ice" | "cold" => &["bang", "thuy", "tam", "chan_nga"],
        "loi" | "thunder" | "lightning" => &["loi", "van_kiep", "kiep", "thien_dao"],
        "phong" | "wind" => &["phong", "tieu_dao", "bien_huyen", "kiem"],
        "hon_don" | "chaos" => &["hon_don", "nghich", "can_khon", "luan_hoi"],
        "am" => &["am", "am_tinh", "am_khi", "ma"],
        "quang" | "light" => &["quang", "nhat_duong", "bo_de", "thien_dao"],
        "sword" => &["kiem", "kim", "nhat_khi"],
        "spear" => &["thuong", "con", "dai_dung"],
        "staff" => &["con", "thuong", "thuan_bash"],
        "fist" => &["dai_dung", "chan_nga", "tho"],
        "palm" => &["tam", "chan_nga", "bich_thuy"],
        "ward" => &["thuan_bash", "bao_ho", "tran_array", "tho"],
        "heal" => &["dan", "duong_sinh", "moc", "bo_de"],
        "poison" => &["doc", "moc", "am_khi"],
        "curse" => &["am", "doc", "ma", "cam_che"],
        "soul" => &["hon_phach", "bo_de", "tam", "bi_ai"],
        "companion" => &["thu", "bach_ho", "bao_ho", "phan_than"],
        "song" => &["cam", "ba_hi", "tam"],
        _ => &[],
    }
}

/// Returns `(scope_tag, category)` signal for an equipped artifact base slug (32 bases).
#[must_use]
pub fn item_base_signal(base_id: &str) -> Option<(&'static str, &'static str)> {
    match base_id {
        "phi_kiem" => Some(("sword", "arms")),
        "thuong" | "mao" | "tien_tieu" => Some(("pierce", "arms")),
        "con" | "phu" | "lac_thiet" => Some(("weapon", "arms")),
        "cung" => Some(("bow", "arms")),
        "bua_ren" => Some(("weapon", "craft")),
        "cham" => Some(("pierce", "arts")),
        "keo_cat" => Some(("bleed", "arms")),
        "sao_do" | "cam" => Some(("force", "arts")),
        "phien" | "quat_so" => Some(("fan", "arts")),
        "an" => Some(("seal", "rules")),
        "ban_tinh" => Some(("formation", "craft")),
        "but_long" => Some(("seal", "craft")),
        "chuong_rong" | "kinh" | "huong_lo" => Some(("soul", "soul")),
        "loi_truong" => Some(("lightning", "element")),
        "giap" | "thuan" => Some(("physical", "defense")),
        "dao_bao" | "chuong" => Some(("force", "defense")),
        "ho_lo" => Some(("buff", "craft")),
        "ky" | "co" => Some(("formation", "craft")),
        "dang" => Some(("fire", "soul")),
        "nhan" => Some(("buff", "life")),
        "ngoc_boi" => Some(("buff", "defense")),
        _ => None,
    }
}

/// Signal bundle associated with one of the 19 Cluster Mastery groups.
pub struct MasterySignal {
    /// Target Way category.
    pub category: &'static str,
    /// Theme stat keys.
    pub stats: &'static [&'static str],
    /// Combat/modifier scope tags.
    pub scopes: &'static [&'static str],
}

/// Returns dynamic 301-Way affinity signals for a Cluster Mastery group ID (19 groups).
#[must_use]
pub fn mastery_group_signal(group_id: &str) -> Option<MasterySignal> {
    Some(match group_id {
        "fire_offense" => MasterySignal {
            category: "element",
            stats: &["attack_pct", "resist_pen_pct"],
            scopes: &["fire", "hoa"],
        },
        "water_ice" => MasterySignal {
            category: "element",
            stats: &["attack_pct", "status_duration_pct"],
            scopes: &["cold", "thuy", "bang"],
        },
        "wood_wind" => MasterySignal {
            category: "element",
            stats: &["attack_pct", "art_speed_pct"],
            scopes: &["moc", "phong"],
        },
        "earth_weight" => MasterySignal {
            category: "defense",
            stats: &["defense_pct", "block_rating"],
            scopes: &["tho", "physical"],
        },
        "metal_blade" => MasterySignal {
            category: "arms",
            stats: &["artifact_attack_pct", "pierce_pct"],
            scopes: &["sword", "kim", "physical"],
        },
        "variant_chaos" => MasterySignal {
            category: "heaven",
            stats: &["resist_pen_pct", "element_affinity_pct"],
            scopes: &["lightning", "light", "chaos", "loi"],
        },
        "crit_precision" => MasterySignal {
            category: "arms",
            stats: &["crit_chance_pct", "crit_damage_pct", "accuracy_pct"],
            scopes: &[],
        },
        "art_tempo" => MasterySignal {
            category: "arts",
            stats: &["art_speed_pct", "art_cost_pct", "basic_speed_pct"],
            scopes: &["art", "basic"],
        },
        "penetration" => MasterySignal {
            category: "arms",
            stats: &["pierce_pct", "resist_pen_pct"],
            scopes: &["pierce"],
        },
        "ailment_curse" => MasterySignal {
            category: "rules",
            stats: &[
                "stack_effect_pct",
                "stack_duration_pct",
                "status_duration_pct",
            ],
            scopes: &["over_time", "poison", "curse"],
        },
        "vitality_regen" => MasterySignal {
            category: "life",
            stats: &["khi_huyet_pct", "health_regen_pct", "healing_pct"],
            scopes: &["buff"],
        },
        "linh_luc_flow" => MasterySignal {
            category: "arts",
            stats: &[
                "linh_luc_pct",
                "linh_luc_regen_pct",
                "linh_luc_regen_inc_pct",
            ],
            scopes: &[],
        },
        "guard_ward" => MasterySignal {
            category: "defense",
            stats: &[
                "defense_pct",
                "block_rating",
                "body_shield_pct",
                "ward_efficiency_pct",
            ],
            scopes: &["force", "physical"],
        },
        "evasion_shadow" => MasterySignal {
            category: "life",
            stats: &["evade_pct", "stealth", "escape_pct", "travel_speed_pct"],
            scopes: &["am", "phong"],
        },
        "soul_mind" => MasterySignal {
            category: "soul",
            stats: &[
                "x_soul",
                "soul_res_pct",
                "than_thuc_pct",
                "tam_ma_resist_pct",
            ],
            scopes: &["soul"],
        },
        "companion" => MasterySignal {
            category: "companion",
            stats: &[
                "companion_power_pct",
                "companion_health_pct",
                "taming_chance",
            ],
            scopes: &["beast", "creature"],
        },
        "formation_alchemy" => MasterySignal {
            category: "craft",
            stats: &[
                "formation_power_pct",
                "alchemy_success",
                "talisman_power_pct",
                "pill_effect_pct",
            ],
            scopes: &["formation", "seal"],
        },
        "cult_breakthrough" => MasterySignal {
            category: "heaven",
            stats: &[
                "cultivation_speed_pct",
                "breakthrough_chance",
                "lifespan_pct",
            ],
            scopes: &[],
        },
        "cult_talents" => MasterySignal {
            category: "life",
            stats: &["ngo_tinh", "can_cot", "dao_tam", "khi_van", "mi_luc"],
            scopes: &[],
        },
        _ => return None,
    })
}

/// Maps a combat art tag to its inferred Way category.
#[must_use]
pub fn art_tag_category(tag: &str) -> Option<&'static str> {
    match tag {
        "sword" | "spear" | "staff" | "axe" | "bow" | "fist" | "palm" | "blade" => Some("arms"),
        "ward" | "shield" | "guard" => Some("defense"),
        "soul" | "mind" => Some("soul"),
        "companion" | "beast" | "swarm" => Some("companion"),
        "talisman" | "formation" | "alchemy" => Some("craft"),
        "heal" => Some("life"),
        "song" => Some("arts"),
        "curse" => Some("rules"),
        "poison" | "fire" | "cold" | "lightning" | "light" => Some("element"),
        "chaos" => Some("heaven"),
        _ => None,
    }
}

/// Returns curated sect signature Ways for `sect_key`.
#[must_use]
pub fn sect_signature_list(sect_key: &str) -> &'static [&'static str] {
    for &(k, ways) in &SECT_SIGNATURE_WAYS {
        if k == sect_key {
            return ways;
        }
    }
    if sect_key.is_empty() {
        &ROGUE_SIGNATURE_WAYS
    } else {
        &GENERIC_SECT_SIGNATURE_WAYS
    }
}
