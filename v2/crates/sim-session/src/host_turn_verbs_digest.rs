//! Deterministic seclusion digest & per-season receipt tracker (`T-059`).
//!
//! Accumulates per-season summary items and snapshots player state (ties, rivals, sect,
//! standing, Tu Vi, levels, unlockable options) across `Cultivate` / `ClosedDoor` /
//! `RetreatUntilRipe` loops using authored EN/VI/ZH templates (zero LLM).
//! Aligned strictly to `RC-W5AR6-06`, `RC-W5AR6-07`, `RC-W5AR6-08`, and `RC-W5AR6-10`.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{SeclusionDigestDto, SeclusionSeasonReceiptDto, TurnVerb};
use sim_core::PersonId;

use crate::host::SimHost;
use crate::views::Lang;

const MAX_SEASON_RECEIPTS: usize = 60;

#[derive(Debug, Clone, Default)]
struct UnlockSnapshot {
    breakthrough: bool,
    ripe_herb: bool,
    tribulation: bool,
    auction: bool,
    dao_points: bool,
}

impl UnlockSnapshot {
    /// Lightweight unlock capture skipping full `preflight::analyze_person` (`RC-W5AR6-08`).
    fn capture(host: &SimHost, pid: PersonId) -> Self {
        let Some(p) = host.db.people.get(pid) else {
            return Self::default();
        };
        let gd = host.game_data.as_deref();
        let at_bottleneck = gd.is_some_and(|d| sim_rules::cultivation::ladder::at_bottleneck(p, d));
        let ripe_herb =
            crate::views::advisor_summary::count_ripe_herbs(p, p.id.as_str(), &host.db, gd) > 0;
        let tribulation = crate::views::advisor_summary::is_tribulation_ready(p, &host.session, gd);
        let auction = crate::views::advisor_summary::count_visible_open_auctions(
            &host.session,
            &host.db,
            host.observer_mode,
        ) > 0;
        let dao_points = p.tree_points.unwrap_or(0) > 0;
        Self {
            breakthrough: at_bottleneck,
            ripe_herb,
            tribulation,
            auction,
            dao_points,
        }
    }

    fn newly_unlocked(&self, after: &Self, lang: Lang) -> Vec<String> {
        let mut out = Vec::new();
        if !self.breakthrough && after.breakthrough {
            out.push(
                lang.pick("Breakthrough ready", "Sẵn sàng đột phá", "可尝试突破")
                    .to_owned(),
            );
        }
        if !self.tribulation && after.tribulation {
            out.push(
                lang.pick(
                    "Heavenly Tribulation ready",
                    "Sẵn sàng độ thiên kiếp",
                    "可渡天劫",
                )
                .to_owned(),
            );
        }
        if !self.ripe_herb && after.ripe_herb {
            out.push(
                lang.pick("Spirit herb ripe", "Linh thảo chín", "灵草成熟")
                    .to_owned(),
            );
        }
        if !self.auction && after.auction {
            out.push(
                lang.pick("Auction opened", "Đấu giá mở cửa", "拍卖会开启")
                    .to_owned(),
            );
        }
        if !self.dao_points && after.dao_points {
            out.push(
                lang.pick("Dao points available", "Có điểm Đạo Đồ", "有未分配道点")
                    .to_owned(),
            );
        }
        out
    }
}

/// Live accumulator for multi-season seclusion/cultivation loops (`T-059`).
#[derive(Debug, Clone)]
pub(super) struct SeclusionTracker {
    active: bool,
    verb: TurnVerb,
    pid: PersonId,
    start_level: i64,
    start_realm: i64,
    start_ties: BTreeSet<String>,
    start_rivals: BTreeSet<String>,
    known_dead_ids: BTreeSet<String>,
    start_sect_id: Option<String>,
    start_sect_standing: f64,
    start_unlocks: UnlockSnapshot,
    total_tu_vi_gained: f64,
    known_deaths: u32,
    receipts: Vec<SeclusionSeasonReceiptDto>,
}

/// Collects ties and FoW-safe rivals involving `pid` via `db.ties_by_person(pid)` (`RC-W5AR6-08`).
///
/// - Secret unidirectional NPC feuds (`feud` lacking `p_str`) are never exposed.
/// - Soft `"rival"` is mutual; soft `"enmity"` is checked directionally (`dir[p_str] > 0`).
/// - Dead rivals are only dropped once announced via `known_dead_ids` (never leaking off-screen deaths).
fn collect_ties_and_rivals(
    host: &SimHost,
    pid: PersonId,
    known_dead_ids: &BTreeSet<String>,
) -> (BTreeSet<String>, BTreeSet<String>) {
    let p_str = pid.to_string();
    let tcfg = crate::views::story::ties_config_from_gd(host.game_data.as_deref());
    let abs_s = crate::views::resolve_clock_abs_season(host.year, host.season, &host.db);
    let mut ties = BTreeSet::new();
    let mut rivals = BTreeSet::new();
    for tid in host.db.ties_by_person(pid) {
        let Some(rec) = host.db.ties.get(*tid) else {
            continue;
        };
        let other = if rec.a == p_str {
            Some(rec.b.as_str())
        } else if rec.b == p_str {
            Some(rec.a.as_str())
        } else {
            None
        };
        let Some(other_id) = other else {
            continue;
        };
        ties.insert(rec.id.clone());
        if known_dead_ids.contains(other_id) {
            continue;
        }
        let has_player_feud = rec
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key(&p_str));
        let soft_kind = rec
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str);
        let is_soft_rival = match soft_kind {
            Some("rival") => true,
            Some("enmity") => {
                let dir_entry = rec
                    .soft
                    .as_ref()
                    .and_then(|s| s.get("dir"))
                    .and_then(Value::as_object)
                    .and_then(|d| d.get(&p_str));
                match dir_entry {
                    Some(Value::Object(_)) => sim_world::ties::soft_s(&tcfg, rec, pid, abs_s) > 0,
                    Some(v) => v.as_f64().is_some_and(|n| n > 0.0),
                    None => false,
                }
            }
            _ => false,
        };
        if has_player_feud || is_soft_rival {
            rivals.insert(other_id.to_owned());
        }
    }
    (ties, rivals)
}

fn player_sect_standing(host: &SimHost, pid: PersonId) -> (Option<String>, f64) {
    let sect_id = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.sect_id.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let Some(ref sid_str) = sect_id else {
        return (None, 0.0);
    };
    let standing = sid_str
        .parse::<sim_core::SectId>()
        .ok()
        .and_then(|sid| {
            let key = sim_world::sects::members::standing_key(sid, pid);
            host.db.standing.get(&key).map(|st| st.standing)
        })
        .unwrap_or(0.0);
    (sect_id, standing)
}

fn season_label(season: u32, lang: Lang) -> &'static str {
    match (season.rem_euclid(4), lang) {
        (0, Lang::Vi) => "Xuân",
        (1, Lang::Vi) => "Hạ",
        (2, Lang::Vi) => "Thu",
        (_, Lang::Vi) => "Đông",
        (0, Lang::Zh) => "春",
        (1, Lang::Zh) => "夏",
        (2, Lang::Zh) => "秋",
        (_, Lang::Zh) => "冬",
        (0, Lang::En) => "Spring",
        (1, Lang::En) => "Summer",
        (2, Lang::En) => "Autumn",
        (_, Lang::En) => "Winter",
    }
}

fn fmt_num(v: f64) -> String {
    if v.abs() >= 100.0 || (v - v.round()).abs() < 0.05 {
        format!("{:.0}", v.round())
    } else {
        format!("{v:.1}")
    }
}

/// Localizes all canonical `detect_blocker` kinds across EN/VI/ZH (zero raw snake_case leaks).
pub(super) fn blocker_kind_label(blocker_kind: Option<&str>, lang: Lang) -> &'static str {
    match blocker_kind.unwrap_or("event").trim() {
        "life_over" => lang.pick("life ended", "mệnh chung", "寿元终结"),
        "perk" | "perk_picker" => lang.pick("destiny perk offer", "chọn khí vận", "天命机缘"),
        "way_glimpse" => lang.pick("Dao Way glimpse", "cảm ngộ đạo lộ", "大道感悟"),
        "tribulation" | "tribulation_reward" => {
            lang.pick("heavenly tribulation", "thiên kiếp", "天劫")
        }
        "mercy" => lang.pick("mercy decision", "phán quyết sinh tử", "生杀决断"),
        "auction" => lang.pick("open auction", "đấu giá mở cửa", "拍卖会"),
        _ => lang.pick("narrative event", "biến cố chờ xử lý", "待决事件"),
    }
}

fn wake_reason_label(
    verb: TurnVerb,
    stop_reason: &str,
    blocker_kind: Option<&str>,
    lang: Lang,
) -> String {
    match stop_reason {
        "life_over" => lang
            .pick("Life ended", "Sinh mệnh kết thúc", "寿终")
            .to_owned(),
        "modal_blocker" => {
            let bk = blocker_kind_label(blocker_kind, lang);
            match lang {
                Lang::Vi => format!("Có {bk}"),
                Lang::Zh => format!("遇到{bk}"),
                Lang::En => format!("Pending {bk}"),
            }
        }
        "breakthrough_bottleneck" => lang
            .pick(
                "Breakthrough bottleneck reached",
                "Chạm bình cảnh đột phá",
                "触及突破瓶颈",
            )
            .to_owned(),
        "critical_health" => lang
            .pick(
                "Critical health or injury",
                "Trọng thương nguy kịch",
                "身受重伤",
            )
            .to_owned(),
        "low_lifespan" => lang
            .pick("Low lifespan warning", "Thọ nguyên báo động", "寿元将尽")
            .to_owned(),
        "ripe_herb" => lang
            .pick("Spirit herb ripened", "Linh thảo đã chín", "灵草成熟")
            .to_owned(),
        "herb_batch_ready" => lang
            .pick(
                "Herb batch ready to brew",
                "Đã gom đủ linh thảo luyện đan",
                "灵草已齐可开炉",
            )
            .to_owned(),
        "known_death" => lang
            .pick("A known cultivator died", "Người quen qua đời", "故人陨落")
            .to_owned(),
        "quest_deadline" => lang
            .pick(
                "Quest deadline approaching",
                "Nhiệm vụ sắp hết hạn",
                "任务将到期",
            )
            .to_owned(),
        "heart_demon" => lang
            .pick("Heart demon stirred", "Tâm ma dấy động", "心魔滋生")
            .to_owned(),
        "watched_auction" => lang
            .pick(
                "Watched auction opened",
                "Đấu giá theo dõi mở",
                "关注拍卖开启",
            )
            .to_owned(),
        "upkeep_shortfall" => lang
            .pick(
                "Abode upkeep shortfall",
                "Thiếu phí động phủ",
                "洞府维护不足",
            )
            .to_owned(),
        "open_secret_realm" => lang
            .pick("Secret realm opened", "Bí cảnh mở cửa", "秘境开启")
            .to_owned(),
        _ if matches!(verb, TurnVerb::Cultivate) => lang
            .pick(
                "Cultivation session completed",
                "Hoàn tất kỳ tu luyện",
                "修炼完成",
            )
            .to_owned(),
        _ => lang
            .pick(
                "Scheduled seclusion completed",
                "Hoàn tất kỳ bế quan",
                "闭关期满",
            )
            .to_owned(),
    }
}

fn localized_season_highlight(
    host: &SimHost,
    out: &crate::ticker::SeasonOutcome,
    lang: Lang,
) -> Option<String> {
    let first = out.highlights.first()?;
    if lang == Lang::En {
        return (!first.text_markup.trim().is_empty()).then(|| first.text_markup.clone());
    }
    let ev = host
        .db
        .events
        .iter()
        .next_back()
        .filter(|(_, e)| e.id == first.id)
        .map(|(_, e)| e)
        .or_else(|| {
            host.db
                .events
                .iter()
                .rev()
                .take(32)
                .find(|(_, e)| e.id == first.id)
                .map(|(_, e)| e)
        })?;
    let loc = crate::views::story::localized_event_text_with_context(
        ev,
        &host.settings.locale,
        host.game_data.as_deref(),
        Some(&host.db),
    );
    (!loc.trim().is_empty() && loc != first.text_markup).then_some(loc)
}

impl SeclusionTracker {
    /// Captures baseline state before a turn-verb loop (including `T-050` rollover step).
    #[must_use]
    pub(super) fn start(host: &SimHost, pid: PersonId, verb: TurnVerb) -> Self {
        let active = matches!(
            verb,
            TurnVerb::Cultivate | TurnVerb::ClosedDoor | TurnVerb::RetreatUntilRipe
        );
        if !active {
            return Self {
                active: false,
                verb,
                pid,
                start_level: 0,
                start_realm: 0,
                start_ties: BTreeSet::new(),
                start_rivals: BTreeSet::new(),
                known_dead_ids: BTreeSet::new(),
                start_sect_id: None,
                start_sect_standing: 0.0,
                start_unlocks: UnlockSnapshot::default(),
                total_tu_vi_gained: 0.0,
                known_deaths: 0,
                receipts: Vec::new(),
            };
        }
        let (level, realm) = host
            .db
            .people
            .get(pid)
            .map_or((0, 0), |p| (p.level, p.realm_index));
        let known_dead_ids = BTreeSet::new();
        let (start_ties, start_rivals) = collect_ties_and_rivals(host, pid, &known_dead_ids);
        let (start_sect_id, start_sect_standing) = player_sect_standing(host, pid);
        let start_unlocks = UnlockSnapshot::capture(host, pid);
        Self {
            active: true,
            verb,
            pid,
            start_level: level,
            start_realm: realm,
            start_ties,
            start_rivals,
            known_dead_ids,
            start_sect_id,
            start_sect_standing,
            start_unlocks,
            total_tu_vi_gained: 0.0,
            known_deaths: 0,
            receipts: Vec::new(),
        }
    }

    /// Captures `(tu_vi, level, realm_index)` right before a single season step.
    #[must_use]
    pub(super) fn step_pre(&self, host: &SimHost) -> (f64, i64, i64) {
        if !self.active {
            return (0.0, 0, 0);
        }
        host.db
            .people
            .get(self.pid)
            .map_or((0.0, 0, 0), |p| (p.tu_vi, p.level, p.realm_index))
    }

    /// Records one completed season step into `season_receipts`, reconstructing Tu Vi spent
    /// across crossed level/realm thresholds (`RC-W5AR6-06`).
    pub(super) fn record_step(
        &mut self,
        host: &SimHost,
        pre: (f64, i64, i64),
        out: &crate::ticker::SeasonOutcome,
        step_stop: Option<&str>,
    ) {
        if !self.active {
            return;
        }
        let lang = Lang::of(&host.settings.locale);
        let (post_tu_vi, post_level, _post_realm) = host
            .db
            .people
            .get(self.pid)
            .map_or(pre, |p| (p.tu_vi, p.level, p.realm_index));
        let mut crossed_cost = 0.0_f64;
        if let Some(gd) = host.game_data.as_deref()
            && post_level > pre.1
        {
            for lv in pre.1..post_level {
                let r = sim_rules::cultivation::ladder::realm_of_level(gd, lv);
                let hi = sim_rules::cultivation::ladder::band(gd, r)[1];
                if lv < hi {
                    crossed_cost += sim_rules::cultivation::ladder::level_cost(gd, lv);
                } else {
                    crossed_cost += sim_rules::cultivation::ladder::bar_cost(gd, r);
                }
            }
        }
        let tu_vi_delta = (post_tu_vi - pre.0 + crossed_cost).max(0.0);
        self.total_tu_vi_gained += tu_vi_delta;
        let levels_gained = (post_level - pre.1).max(0) as i32;
        for &dead_pid in &out.known_deaths {
            self.known_dead_ids.insert(dead_pid.to_string());
        }
        self.known_deaths = self
            .known_deaths
            .saturating_add(u32::try_from(out.known_deaths.len()).unwrap_or(0));

        let highlight = if !out.known_deaths.is_empty() {
            Some(match lang {
                Lang::Vi => format!("{} người quen qua đời", out.known_deaths.len()),
                Lang::Zh => format!("{} 位故人陨落", out.known_deaths.len()),
                Lang::En => format!("{} known death(s)", out.known_deaths.len()),
            })
        } else if let Some(sr) = step_stop.filter(|s| *s != "completed") {
            Some(wake_reason_label(
                self.verb,
                sr,
                out.blocker.as_ref().map(|b| b.kind.as_str()),
                lang,
            ))
        } else if out.upkeep_shortfall {
            Some(
                lang.pick(
                    "Abode upkeep shortfall",
                    "Thiếu phí động phủ",
                    "洞府维护不足",
                )
                .to_owned(),
            )
        } else if out.hit_pinnacle {
            Some(
                lang.pick("Breakthrough bottleneck", "Bình cảnh đột phá", "触及瓶颈")
                    .to_owned(),
            )
        } else {
            localized_season_highlight(host, out, lang)
        };

        let s_lbl = season_label(out.season, lang);
        let line = if levels_gained > 0 {
            match lang {
                Lang::Vi => format!(
                    "N{} {s_lbl}: +{} tu vi, tăng {levels_gained} tầng",
                    out.year,
                    fmt_num(tu_vi_delta)
                ),
                Lang::Zh => format!(
                    "{}年{s_lbl}：修为 +{}，突破 {levels_gained} 层",
                    out.year,
                    fmt_num(tu_vi_delta)
                ),
                Lang::En => format!(
                    "Y{} {s_lbl}: +{} Tu Vi, +{levels_gained} layer(s)",
                    out.year,
                    fmt_num(tu_vi_delta)
                ),
            }
        } else {
            match lang {
                Lang::Vi => format!("N{} {s_lbl}: +{} tu vi", out.year, fmt_num(tu_vi_delta)),
                Lang::Zh => format!("{}年{s_lbl}：修为 +{}", out.year, fmt_num(tu_vi_delta)),
                Lang::En => format!("Y{} {s_lbl}: +{} Tu Vi", out.year, fmt_num(tu_vi_delta)),
            }
        };

        if self.receipts.len() < MAX_SEASON_RECEIPTS || highlight.is_some() {
            if self.receipts.len() >= MAX_SEASON_RECEIPTS {
                if let Some(pos) = self.receipts.iter().position(|r| r.highlight.is_none()) {
                    self.receipts.remove(pos);
                } else {
                    self.receipts.remove(0);
                }
            }
            self.receipts.push(SeclusionSeasonReceiptDto {
                year: out.year,
                season: out.season,
                tu_vi_delta,
                levels_gained,
                line,
                highlight,
            });
        }
    }

    /// Finalizes `(Option<SeclusionDigestDto>, Option<Vec<SeclusionSeasonReceiptDto>>)`.
    #[must_use]
    pub(super) fn finalize(
        self,
        host: &SimHost,
        seasons_elapsed: u32,
        stop_reason: &str,
        blocker_kind: Option<&str>,
    ) -> (
        Option<SeclusionDigestDto>,
        Option<Vec<SeclusionSeasonReceiptDto>>,
    ) {
        if !self.active || seasons_elapsed == 0 {
            return (None, None);
        }
        let lang = Lang::of(&host.settings.locale);
        let (end_level, end_realm) = host
            .db
            .people
            .get(self.pid)
            .map_or((self.start_level, self.start_realm), |p| {
                (p.level, p.realm_index)
            });
        let tu_vi_gained = self.total_tu_vi_gained.max(0.0);
        let levels_gained = (end_level - self.start_level).max(0) as i32;
        let realm_changed = end_realm != self.start_realm;

        let (end_ties, end_rivals) = collect_ties_and_rivals(host, self.pid, &self.known_dead_ids);
        let new_ties_count = end_ties.difference(&self.start_ties).count() as i32;
        let lost_ties_count = self.start_ties.difference(&end_ties).count() as i32;
        let rivals_delta = end_rivals.len() as i32 - self.start_rivals.len() as i32;

        let (end_sect_id, end_sect_standing) = player_sect_standing(host, self.pid);
        let sect_changed = end_sect_id != self.start_sect_id;
        let sect_standing_delta = if !sect_changed && end_sect_id.is_some() {
            end_sect_standing - self.start_sect_standing
        } else {
            0.0
        };

        let end_unlocks = UnlockSnapshot::capture(host, self.pid);
        let newly_unlocked = self.start_unlocks.newly_unlocked(&end_unlocks, lang);

        let mut lines: Vec<String> = Vec::with_capacity(5);
        lines.push(if realm_changed {
            match lang {
                Lang::Vi => format!(
                    "Tu luyện: +{} tu vi, đột phá cảnh giới ({seasons_elapsed} mùa).",
                    fmt_num(tu_vi_gained)
                ),
                Lang::Zh => format!(
                    "修炼：修为 +{}，境界跃迁（历时 {seasons_elapsed} 季）。",
                    fmt_num(tu_vi_gained)
                ),
                Lang::En => format!(
                    "Cultivation: +{} Tu Vi, realm advanced over {seasons_elapsed} season(s).",
                    fmt_num(tu_vi_gained)
                ),
            }
        } else if levels_gained > 0 {
            match lang {
                Lang::Vi => format!(
                    "Tu luyện: +{} tu vi, tăng {levels_gained} tầng ({seasons_elapsed} mùa).",
                    fmt_num(tu_vi_gained)
                ),
                Lang::Zh => format!(
                    "修炼：修为 +{}，精进 {levels_gained} 层（历时 {seasons_elapsed} 季）。",
                    fmt_num(tu_vi_gained)
                ),
                Lang::En => format!(
                    "Cultivation: +{} Tu Vi, +{levels_gained} layer(s) over {seasons_elapsed} season(s).",
                    fmt_num(tu_vi_gained)
                ),
            }
        } else {
            match lang {
                Lang::Vi => format!(
                    "Tu luyện: +{} tu vi qua {seasons_elapsed} mùa.",
                    fmt_num(tu_vi_gained)
                ),
                Lang::Zh => format!(
                    "修炼：历时 {seasons_elapsed} 季，修为 +{}。",
                    fmt_num(tu_vi_gained)
                ),
                Lang::En => format!(
                    "Cultivation: +{} Tu Vi over {seasons_elapsed} season(s).",
                    fmt_num(tu_vi_gained)
                ),
            }
        });
        lines.push(match lang {
            Lang::Vi => format!(
                "Nhân mạch: +{new_ties_count} kết giao, -{lost_ties_count} đứt gãy, đối thủ {rivals_delta:+}, {} người quen qua đời.",
                self.known_deaths
            ),
            Lang::Zh => format!(
                "因果：新结 {new_ties_count}，失散 {lost_ties_count}，宿敌变化 {rivals_delta:+}，故人陨落 {}。",
                self.known_deaths
            ),
            Lang::En => format!(
                "Ties & rivals: +{new_ties_count} new, -{lost_ties_count} ended, rivals {rivals_delta:+}, {} known death(s).",
                self.known_deaths
            ),
        });
        lines.push(if sect_changed {
            match lang {
                Lang::Vi => "Tông môn: địa vị tông môn đã thay đổi.".to_owned(),
                Lang::Zh => "宗门：所属宗门已发生变动。".to_owned(),
                Lang::En => "Sect: your sect affiliation changed during seclusion.".to_owned(),
            }
        } else if end_sect_id.is_some() {
            match lang {
                Lang::Vi => {
                    format!("Tông môn: cống hiến/uy vọng thay đổi {sect_standing_delta:+.1}.")
                }
                Lang::Zh => format!("宗门：宗门声望变化 {sect_standing_delta:+.1}。"),
                Lang::En => format!("Sect: standing changed by {sect_standing_delta:+.1}."),
            }
        } else {
            match lang {
                Lang::Vi => "Tông môn: vẫn là tán tu tự do.".to_owned(),
                Lang::Zh => "宗门：仍为无门无派散修。".to_owned(),
                Lang::En => "Sect: remained a wandering cultivator.".to_owned(),
            }
        });
        if !newly_unlocked.is_empty() {
            lines.push(format!(
                "{}: {}.",
                lang.pick("Unlocked", "Mới mở", "新解锁"),
                newly_unlocked.join(", ")
            ));
        }
        let wake_lbl = wake_reason_label(self.verb, stop_reason, blocker_kind, lang);
        lines.push(format!(
            "{}: {wake_lbl}.",
            lang.pick("Wake reason", "Lý do tỉnh", "出关缘由")
        ));

        let digest = SeclusionDigestDto {
            verb: super::host_turn_verbs_receipt::verb_slug(self.verb).to_owned(),
            seasons_elapsed,
            wake_reason: stop_reason.to_owned(),
            tu_vi_gained,
            levels_gained,
            realm_changed,
            new_ties_count,
            lost_ties_count,
            known_deaths_count: self.known_deaths,
            rivals_delta,
            sect_changed,
            sect_standing_delta,
            newly_unlocked,
            lines,
        };
        (Some(digest), Some(self.receipts))
    }
}

#[cfg(test)]
mod tests {
    use std::num::NonZeroU32;

    use serde_json::json;
    use sim_core::TieId;
    use sim_data::TieRecord;

    use super::*;

    fn nz(n: u32) -> NonZeroU32 {
        NonZeroU32::new(n).expect("nonzero")
    }

    #[test]
    fn blocker_and_herb_batch_labels_localized_without_raw_slugs() {
        let kinds = [
            "life_over",
            "perk",
            "perk_picker",
            "way_glimpse",
            "tribulation",
            "tribulation_reward",
            "mercy",
            "auction",
            "event",
        ];
        let raw_slugs = [
            "life_over",
            "perk_picker",
            "way_glimpse",
            "tribulation_reward",
            "herb_batch_ready",
            "modal_blocker",
        ];
        for lang in [Lang::En, Lang::Vi, Lang::Zh] {
            for k in kinds {
                let lbl = blocker_kind_label(Some(k), lang);
                assert!(!lbl.trim().is_empty(), "empty label for {k}");
                let wake = wake_reason_label(TurnVerb::ClosedDoor, "modal_blocker", Some(k), lang);
                for slug in raw_slugs {
                    assert!(
                        !lbl.contains(slug) && !wake.contains(slug),
                        "raw slug '{slug}' leaked in '{wake}' ({lang:?})"
                    );
                }
            }
            let hb = wake_reason_label(TurnVerb::RetreatUntilRipe, "herb_batch_ready", None, lang);
            assert!(!hb.trim().is_empty() && !hb.contains("herb_batch_ready"));
        }
        assert!(
            wake_reason_label(
                TurnVerb::ClosedDoor,
                "modal_blocker",
                Some("way_glimpse"),
                Lang::En
            )
            .contains("Dao Way glimpse")
        );
        assert!(
            wake_reason_label(
                TurnVerb::ClosedDoor,
                "modal_blocker",
                Some("tribulation_reward"),
                Lang::Zh
            )
            .contains("天劫")
        );
        assert!(
            wake_reason_label(
                TurnVerb::ClosedDoor,
                "modal_blocker",
                Some("perk_picker"),
                Lang::Vi
            )
            .contains("chọn khí vận")
        );
    }

    #[test]
    fn collect_ties_and_rivals_handles_live_object_enmity_decay_and_fow() {
        let mut host = SimHost::new(42);
        let pid = PersonId::new(nz(1));
        let abs_s = crate::views::resolve_clock_abs_season(host.year, host.season, &host.db);
        let add_tie = |h: &mut SimHost, id: u32, val: Value| {
            let rec: TieRecord = serde_json::from_value(val).expect("valid TieRecord");
            h.db_mut().upsert_tie(TieId::new(nz(id)), rec);
        };
        // Active live object enmity held by p1 -> INCLUDED.
        add_tie(
            &mut host,
            1,
            json!({"id":"t1","a":"p1","b":"p2","soft":{"kind":"enmity","dir":{"p1":{"s":5000,"set":abs_s,"cause":"slight"}}}}),
        );
        // Decayed live object enmity held by p1 -> EXCLUDED.
        add_tie(
            &mut host,
            2,
            json!({"id":"t2","a":"p1","b":"p3","soft":{"kind":"enmity","dir":{"p1":{"s":1,"set":abs_s - 500,"cause":"old"}}}}),
        );
        // Inbound NPC-only enmity dir["p4"] -> EXCLUDED.
        add_tie(
            &mut host,
            3,
            json!({"id":"t3","a":"p1","b":"p4","soft":{"kind":"enmity","dir":{"p4":{"s":5000,"set":abs_s,"cause":"slight"}}}}),
        );
        // Secret NPC-only feud lacking p1 -> EXCLUDED.
        add_tie(
            &mut host,
            4,
            json!({"id":"t4","a":"p1","b":"p5","feud":{"p5":{"cause":"secret"}}}),
        );
        // Mutual soft rival -> INCLUDED until known dead.
        add_tie(
            &mut host,
            5,
            json!({"id":"t5","a":"p1","b":"p6","soft":{"kind":"rival"}}),
        );
        let (_, rivals) = collect_ties_and_rivals(&host, pid, &BTreeSet::new());
        assert_eq!(
            rivals,
            BTreeSet::from(["p2".to_owned(), "p6".to_owned()]),
            "expected only active p1 object-enmity p2 and mutual rival p6"
        );
        let known_dead = BTreeSet::from(["p6".to_owned()]);
        let (_, rivals_after_known_death) = collect_ties_and_rivals(&host, pid, &known_dead);
        assert_eq!(
            rivals_after_known_death,
            BTreeSet::from(["p2".to_owned()]),
            "known death must remove rival p6 while off-screen death keeps it"
        );
    }
}
