//! Bilingual (Vietnamese & English) deterministic chronicle prose composers for
//! living eras, marriages, evergreen cycles, emergent arcs, co-location encounters,
//! loans, Dao Lu co-residence, great-power shifts, and permanent ruins.
//!
//! Zero external RNG draws and zero raw internal key strings (`coloc_bond:p491:p4859`, etc.).

use super::prose::{ProseComposer, keyed_index, localize_dynamic_place_name};

/// Composes genuine VI & EN Living Era chronicle text (`era_dao_congress`, etc.).
#[must_use]
pub fn compose_living_era(
    event_id: &str,
    era_kind: &str,
    subject: &str,
    year: i32,
) -> (String, String) {
    let idx = keyed_index(&format!("era:{event_id}:{era_kind}:{year}"), 3).unwrap_or(0);
    match era_kind {
        "era_dao_congress" => {
            let vi = match idx {
                0 => format!("{subject} triệu tập quần hùng khai mở Đại Hội Đạo Luận năm {year}."),
                1 => format!("Năm {year}, chư tông tụ hội về {subject} bàn luận kinh điển cổ."),
                _ => format!("Dưới cờ {subject}, hội luận đạo lớn nhất thập kỷ mở màn năm {year}."),
            };
            let en = match idx {
                0 => format!(
                    "{subject} convened envoys across the realm for the {year} Dao Congress."
                ),
                1 => format!("{year} saw elders gather at {subject} to debate ancient scripture."),
                _ => format!("Under {subject}'s banner, a grand convocation opened in {year}."),
            };
            (vi, en)
        }
        "era_apex_cultivator" => {
            let vi = match idx {
                0 => format!("{subject} được thiên hạ tôn xưng là đệ nhất tu sĩ năm {year}."),
                1 => format!("Sử quan năm {year} ghi danh {subject} đứng đầu quần hùng."),
                _ => format!("Danh tiếng vô song của {subject} vang vọng khắp đại lục năm {year}."),
            };
            let en = match idx {
                0 => format!("{subject} was hailed foremost among cultivators in {year}."),
                1 => format!("{year} chroniclers named {subject} peerless beneath heaven."),
                _ => format!("Songs honoring {subject}'s unmatched Dao echoed through {year}."),
            };
            (vi, en)
        }
        "era_spirit_vein_surge" => {
            let subject_en = localize_dynamic_place_name(subject, true);
            let vi = match idx {
                0 => format!("Linh mạch dưới chân {subject} bùng phát mãnh liệt trong năm {year}."),
                1 => format!(
                    "Sương linh khí phủ kín {subject}, thu hút tán tu bốn phương năm {year}."
                ),
                _ => format!("Năm {year}, địa mạch cổ tại {subject} thức tỉnh tuôn tràn tinh khí."),
            };
            let en = match idx {
                0 => {
                    format!("{subject_en} felt spiritual veins surge beneath its peaks in {year}.")
                }
                1 => format!("{subject_en} glowed with mist as fresh qi welled up ({year})."),
                _ => format!("{subject_en} awakened deep meridians, calling seekers in {year}."),
            };
            (vi, en)
        }
        _ => {
            let subject_en = localize_dynamic_place_name(subject, true);
            let vi = match idx {
                0 => format!("Bầu trời biên giới {subject} đỏ rực mây lạ trong năm {year}."),
                1 => format!("Chiêm tinh gia tại {subject} báo điềm dị tượng năm {year}."),
                _ => format!("Chuông cổ dọc biên cương {subject} tự ngân vang trong năm {year}."),
            };
            let en = match idx {
                0 => format!(
                    "Across {subject_en}, frontier skies burned with crimson clouds in {year}."
                ),
                1 => {
                    format!("Star-readers at {subject_en} traced strange omens overhead ({year}).")
                }
                _ => {
                    format!("Ancient bells along {subject_en}'s marches rang unbidden ({year}).")
                }
            };
            (vi, en)
        }
    }
}

/// Composes genuine VI & EN marriage chronicle text.
#[must_use]
pub fn compose_marriage(event_id: &str, a_name: &str, b_name: &str, year: i32) -> (String, String) {
    let idx = keyed_index(&format!("mar:{event_id}:{year}"), 3).unwrap_or(0);
    let vi = match idx {
        0 => format!("{a_name} cùng {b_name} kết ước đạo lữ trong năm {year}."),
        1 => format!("{a_name} nâng chén ngọc hợp cẩn cùng {b_name} ({year})."),
        _ => format!("{b_name} thề nguyền đồng hành đại đạo suốt kiếp bên {a_name} năm {year}."),
    };
    let en = match idx {
        0 => format!("{a_name} and {b_name} bound their Dao vows in {year}."),
        1 => format!("{a_name} shared jade cups to wed {b_name} ({year})."),
        _ => format!("{b_name} pledged lifelong Dao companionship to {a_name} in {year}."),
    };
    (vi, en)
}

/// Composes genuine VI & EN evergreen cycle chronicle text.
#[must_use]
pub fn compose_evergreen(
    event_id: &str,
    cycle_kind: &str,
    subject: &str,
    year: i32,
) -> (String, String) {
    let idx = keyed_index(&format!("evg:{event_id}:{cycle_kind}:{year}"), 3).unwrap_or(0);
    match cycle_kind {
        "secret_realm" => {
            let subject_en = localize_dynamic_place_name(subject, true);
            match idx {
                0 => (
                    format!("{subject} khai mở bí cảnh năm {year}, vạn tu tranh nhau tiến nhập."),
                    format!(
                        "{subject_en} unsealed a secret realm in {year}, drawing seekers from afar."
                    ),
                ),
                1 => (
                    format!("Năm {year}, cổ cấm tại {subject} nứt mở, cơ duyên bí cảnh lộ thế."),
                    format!(
                        "Ancient wards at {subject_en} parted in {year}, exposing a hidden realm."
                    ),
                ),
                _ => (
                    format!(
                        "Tin {subject} mở bí cảnh năm {year} khiến chư phương tán tu đổ xô tới."
                    ),
                    format!(
                        "Word of a secret realm at {subject_en} in {year} drew cultivators from every march."
                    ),
                ),
            }
        }
        "beast_tide" => {
            let subject_en = localize_dynamic_place_name(subject, true);
            match idx {
                0 => (
                    format!(
                        "{subject} hứng chịu thú triều năm {year}, các tông phái khẩn cấp phòng thủ."
                    ),
                    format!(
                        "{subject_en} faced a sweeping beast tide in {year} as frontier defenses rallied."
                    ),
                ),
                1 => (
                    format!(
                        "Năm {year}, yêu thú tràn qua biên giới {subject}, trận tuyến căng thẳng."
                    ),
                    format!(
                        "Spirit beasts surged across {subject_en} in {year}, testing border wards."
                    ),
                ),
                _ => (
                    format!(
                        "Thú triều dâng trào quanh {subject} năm {year}, tu sĩ khắp nơi ứng chiến."
                    ),
                    format!(
                        "A roaring beast tide swept {subject_en} in {year} before local sects held the line."
                    ),
                ),
            }
        }
        "sect_tournament" => match idx {
            0 => (
                format!("{subject} đăng quang đại hội tông môn năm {year}."),
                format!("{subject} claimed the Grand Sect Tournament crown in {year}."),
            ),
            1 => (
                format!("Năm {year}, đệ tử {subject} áp đảo quần hùng tại đại hội tông môn."),
                format!(
                    "Disciples of {subject} topped the Grand Sect Tournament tables in {year}."
                ),
            ),
            _ => (
                format!(
                    "Đại hội tông môn năm {year} khép lại với danh tiếng vang dội của {subject}."
                ),
                format!("The {year} Grand Sect Tournament ended with {subject} standing foremost."),
            ),
        },
        "grand_auction" => match idx {
            0 => (
                format!("{subject} mở hội đấu giá toàn lục trong năm {year}."),
                format!("{subject} hosted a Continental Grand Auction in {year}."),
            ),
            1 => (
                format!("Năm {year}, kỳ bảo tụ hội tại đại hội đấu giá do {subject} chủ trì."),
                format!("Rare treasures changed hands at {subject}'s grand auction in {year}."),
            ),
            _ => (
                format!("Hội đấu giá năm {year} của {subject} thu hút đông đảo đại năng khắp cõi."),
                format!(
                    "{subject}'s {year} auction drew elders and wealthy clans from across the realm."
                ),
            ),
        },
        _ => match idx {
            0 => (
                format!("Năm {year}, làn sóng kỳ tài nâng bước {subject} tân tinh ra ánh sáng."),
                format!("{year} elevated {subject} rising talents across the continent."),
            ),
            1 => (
                format!("{subject} tân tinh tỏa sáng khắp châu lục trong năm {year}."),
                format!("{subject} prodigies reshaped sect rankings in {year}."),
            ),
            _ => (
                format!("Thiên kiêu {subject} tụ hội khắp cõi năm {year}."),
                format!("{subject} newcomers gathered attention across every province in {year}."),
            ),
        },
    }
}

/// Composes genuine VI & EN emergent arc climax text for all 8 arc families.
#[must_use]
pub fn compose_arc_beat(
    arc_id: &str,
    family: &str,
    winner_name: &str,
    loser_name: &str,
    lethal: bool,
) -> (String, String) {
    let idx = keyed_index(&format!("arc:{arc_id}:{family}"), 4).unwrap_or(0);
    let (vi_fam, en_fam) = match family {
        "blood_vendetta" => ("huyết thù", "blood vendetta"),
        "forbidden_bond" => ("duyên cấm kỵ", "forbidden bond"),
        "relic_scramble" => ("tranh đoạt cổ bảo", "relic scramble"),
        "mentor_betrayal" => ("phản sư", "mentor betrayal"),
        "prodigy_rivalry" => ("tranh phong thiên kiêu", "prodigy rivalry"),
        "sect_schism" => ("nội loạn tông môn", "sect schism"),
        "fallen_sect_revival" => ("phục hưng cựu tông", "fallen-sect revival"),
        _ => ("di sản ẩn sĩ", "hermit inheritance"),
    };
    if lethal {
        let vi = match idx {
            0 => format!("{winner_name} chém hạ {loser_name}, khép lại biến cố {vi_fam} đẫm máu."),
            1 => format!("{winner_name} định đoạt {vi_fam}, khiến {loser_name} bỏ mạng dưới kiếm."),
            2 => format!("{loser_name} ngã xuống trước {winner_name} giữa vòng xoáy {vi_fam}."),
            _ => format!("{winner_name} dứt điểm {loser_name}, chấm dứt ân oán {vi_fam}."),
        };
        let en = match idx {
            0 => format!("{winner_name} struck down {loser_name} to end a bloody {en_fam}."),
            1 => {
                format!("{winner_name} settled a fierce {en_fam} over {loser_name}'s fallen body.")
            }
            2 => format!("{loser_name} fell to {winner_name} at the climax of a {en_fam}."),
            _ => format!("{winner_name} closed a bitter {en_fam} by slaying {loser_name}."),
        };
        (vi, en)
    } else {
        let vi = match idx {
            0 => format!(
                "{winner_name} áp đảo {loser_name} trong biến cố {vi_fam} nhưng giữ mạng đối thủ."
            ),
            1 => format!("{winner_name} thu tay trước {loser_name}, tạm khép lại {vi_fam}."),
            2 => format!(
                "{loser_name} lui bước trước {winner_name} khi {vi_fam} phân định thắng bại."
            ),
            _ => format!(
                "{winner_name} thắng thế trước {loser_name} trong cuộc tranh chấp {vi_fam}."
            ),
        };
        let en = match idx {
            0 => format!(
                "{winner_name} prevailed over {loser_name} in a {en_fam} without a killing blow."
            ),
            1 => format!(
                "{winner_name} bested {loser_name} as their {en_fam} reached an uneasy truce."
            ),
            2 => {
                format!("{loser_name} yielded to {winner_name}, ending the {en_fam} without death.")
            }
            _ => format!("{winner_name} broke {loser_name}'s stand in a tense {en_fam}."),
        };
        (vi, en)
    }
}

/// Composes genuine VI & EN co-location encounter prose (never raw `coloc_bond:p1:p2`).
#[must_use]
pub fn compose_colocation(
    outcome: &str,
    a_name: &str,
    b_name: &str,
    place_name: &str,
    year: i32,
) -> (String, String) {
    let where_vi = if place_name.is_empty() {
        "nơi đất khách"
    } else {
        place_name
    };
    let where_en = if place_name.is_empty() {
        "a remote road".to_owned()
    } else {
        localize_dynamic_place_name(place_name, true)
    };
    match outcome {
        "lethal" => (
            format!("{a_name} hạ sát {b_name} trong trận tử chiến tại {where_vi} năm {year}."),
            format!("{a_name} slew {b_name} in a lethal duel at {where_en} in {year}."),
        ),
        "spar" => (
            format!("{a_name} và {b_name} giao thủ luận đạo tại {where_vi} năm {year}."),
            format!(
                "{a_name} and {b_name} traded blows in a friendly spar at {where_en} ({year})."
            ),
        ),
        "bond" => (
            format!("{a_name} kết giao bằng hữu cùng {b_name} tại {where_vi} năm {year}."),
            format!("{a_name} struck up a warm acquaintance with {b_name} at {where_en} ({year})."),
        ),
        _ => (
            format!("{a_name} cùng {b_name} tình cờ lướt qua nhau tại {where_vi} năm {year}."),
            format!("{a_name} and {b_name} briefly crossed paths at {where_en} ({year})."),
        ),
    }
}

/// Composes genuine VI & EN loan write-off chronicle prose.
#[must_use]
pub fn compose_loan_writeoff(debtor_name: &str, lender_name: &str, year: i32) -> (String, String) {
    (
        format!(
            "Khoản vay giữa {debtor_name} và {lender_name} được xóa sổ do biến cố sinh tử năm {year}."
        ),
        format!(
            "The debt between {debtor_name} and {lender_name} was written off following a death in {year}."
        ),
    )
}

/// Composes genuine VI & EN Dao Lu co-residence chronicle prose.
#[must_use]
pub fn compose_co_reside(actor_name: &str, spouse_name: &str, year: i32) -> (String, String) {
    (
        format!("{spouse_name} chuyển về đồng cư cùng đạo lữ {actor_name} trong năm {year}."),
        format!(
            "{spouse_name} moved to share residence with Dao companion {actor_name} in {year}."
        ),
    )
}

/// Composes genuine VI & EN Great Power sect promotion/demotion prose.
#[must_use]
pub fn compose_sect_shift(sect_name: &str, promoted: bool, year: i32) -> (String, String) {
    if promoted {
        (
            format!("{sect_name} hưng thịnh, bước lên hàng Đại Tông Môn năm {year}."),
            format!("{sect_name} rose to the rank of Great Sect in {year}."),
        )
    } else {
        (
            format!("{sect_name} suy yếu, rời khỏi hàng Đại Tông Môn năm {year}."),
            format!("{sect_name} fell from the ranks of the Great Sects in {year}."),
        )
    }
}

/// Composes genuine VI & EN permanent ruin formation prose.
#[must_use]
pub fn compose_ruin_formed(place_name: &str, kind: &str, year: i32) -> (String, String) {
    let where_vi = if place_name.is_empty() {
        "chốn hoang sơn"
    } else {
        place_name
    };
    let where_en = if place_name.is_empty() {
        "a desolate ridge".to_owned()
    } else {
        localize_dynamic_place_name(place_name, true)
    };
    match kind {
        "ht_fall" => (
            format!("Hóa Thần ngã xuống tại {where_vi} năm {year}, để lại di tích vĩnh cửu."),
            format!(
                "A Deity Transformation master fell at {where_en} in {year}, leaving a permanent ruin."
            ),
        ),
        "calamity" => (
            format!("Đại kiếp quét qua {where_vi} năm {year}, hóa thành tàn tích cổ."),
            format!("A great calamity scarred {where_en} in {year}, carving an enduring ruin."),
        ),
        _ => (
            format!("Chiến trường cổ để lại phế tích tại {where_vi} năm {year}."),
            format!("An ancient battlefield settled into lasting ruins at {where_en} in {year}."),
        ),
    }
}

impl ProseComposer {
    /// Composes genuine VI & EN Living Era chronicle text.
    #[must_use]
    pub fn compose_living_era(
        event_id: &str,
        era_kind: &str,
        subject: &str,
        year: i32,
    ) -> (String, String) {
        compose_living_era(event_id, era_kind, subject, year)
    }

    /// Composes genuine VI & EN marriage chronicle text.
    #[must_use]
    pub fn compose_marriage(
        event_id: &str,
        a_name: &str,
        b_name: &str,
        year: i32,
    ) -> (String, String) {
        compose_marriage(event_id, a_name, b_name, year)
    }

    /// Composes genuine VI & EN evergreen cycle chronicle text.
    #[must_use]
    pub fn compose_evergreen(
        event_id: &str,
        cycle_kind: &str,
        subject: &str,
        year: i32,
    ) -> (String, String) {
        compose_evergreen(event_id, cycle_kind, subject, year)
    }

    /// Composes genuine VI & EN emergent arc climax text.
    #[must_use]
    pub fn compose_arc_beat(
        arc_id: &str,
        family: &str,
        winner_name: &str,
        loser_name: &str,
        lethal: bool,
    ) -> (String, String) {
        compose_arc_beat(arc_id, family, winner_name, loser_name, lethal)
    }

    /// Composes genuine VI & EN co-location encounter prose.
    #[must_use]
    pub fn compose_colocation(
        outcome: &str,
        a_name: &str,
        b_name: &str,
        place_name: &str,
        year: i32,
    ) -> (String, String) {
        compose_colocation(outcome, a_name, b_name, place_name, year)
    }

    /// Composes genuine VI & EN loan write-off prose.
    #[must_use]
    pub fn compose_loan_writeoff(
        debtor_name: &str,
        lender_name: &str,
        year: i32,
    ) -> (String, String) {
        compose_loan_writeoff(debtor_name, lender_name, year)
    }

    /// Composes genuine VI & EN Dao Lu co-residence prose.
    #[must_use]
    pub fn compose_co_reside(actor_name: &str, spouse_name: &str, year: i32) -> (String, String) {
        compose_co_reside(actor_name, spouse_name, year)
    }

    /// Composes genuine VI & EN Great Power sect shift prose.
    #[must_use]
    pub fn compose_sect_shift(sect_name: &str, promoted: bool, year: i32) -> (String, String) {
        compose_sect_shift(sect_name, promoted, year)
    }

    /// Composes genuine VI & EN permanent ruin formation prose.
    #[must_use]
    pub fn compose_ruin_formed(place_name: &str, kind: &str, year: i32) -> (String, String) {
        compose_ruin_formed(place_name, kind, year)
    }
}
