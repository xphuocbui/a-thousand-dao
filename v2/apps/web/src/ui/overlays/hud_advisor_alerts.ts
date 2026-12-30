/**
 * Generates v1's 18 gameplay advisor alert categories (`alert_row.gd:59-108`, `game_menu.gd:62-81`)
 * respecting per-kind mutes (`SettingsAlertMuteGrid.tsx`) and per-season snoozes.
 */

import { useSyncExternalStore } from "react";
import type {
  AbodeDetailView,
  AdvisorSummaryDto,
  AuctionDetailView,
  BeastsDetailView,
  CharacterView,
  DaoDoView,
  PlaceDetailView,
  QuestsView,
} from "@ttd/bridge-types";
import { uiText, type UiLang } from "../components/panel_styles.js";
import type { HudAlertItem } from "../hud/AlertRow.js";
const MUTE_STORAGE_KEY = "ttd2_muted_alert_kinds_v1";
const ALERT_MUTES_CHANGED_EVENT = "ttd:alert-mutes-changed";
const EMPTY_MUTED_SET: ReadonlySet<string> = new Set();

let cachedMutedRaw: string | null | undefined = undefined;
let cachedMutedSet: ReadonlySet<string> = EMPTY_MUTED_SET;

function parseMutedAlertKinds(raw: string): ReadonlySet<string> {
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return EMPTY_MUTED_SET;
    const valid = parsed.filter((s): s is string => typeof s === "string");
    return valid.length > 0 ? new Set(valid) : EMPTY_MUTED_SET;
  } catch {
    return EMPTY_MUTED_SET;
  }
}

/** Reads persisted alert mute IDs without importing `.tsx` UI components (`SettingsAlertMuteGrid.tsx`). */
function readMutedAlertKinds(): ReadonlySet<string> {
  if (typeof window === "undefined") return EMPTY_MUTED_SET;
  try {
    const raw = window.localStorage.getItem(MUTE_STORAGE_KEY);
    if (cachedMutedRaw === raw) return cachedMutedSet;
    cachedMutedRaw = raw;
    cachedMutedSet = raw === null ? EMPTY_MUTED_SET : parseMutedAlertKinds(raw);
    return cachedMutedSet;
  } catch {
    cachedMutedRaw = null;
    cachedMutedSet = EMPTY_MUTED_SET;
    return EMPTY_MUTED_SET;
  }
}

function subscribeMutedAlertKinds(onStoreChange: () => void): () => void {
  if (typeof window === "undefined") return () => undefined;
  const onChange = (): void => {
    cachedMutedRaw = undefined;
    onStoreChange();
  };
  const onStorage = (ev: StorageEvent): void => {
    if (ev.key === null || ev.key === MUTE_STORAGE_KEY) onChange();
  };
  window.addEventListener(ALERT_MUTES_CHANGED_EVENT, onChange);
  window.addEventListener("storage", onStorage);
  return () => {
    window.removeEventListener(ALERT_MUTES_CHANGED_EVENT, onChange);
    window.removeEventListener("storage", onStorage);
  };
}

/** Clears the cached alert-mute snapshot for deterministic unit tests. */
export function resetMutedAlertKindsCache(): void {
  cachedMutedRaw = undefined;
  cachedMutedSet = EMPTY_MUTED_SET;
}

/** Subscribes reactively to persisted alert mutes (`ttd:alert-mutes-changed` + `storage`, `RC-W5B6-06`). */
export function useMutedAlertKinds(): ReadonlySet<string> {
  return useSyncExternalStore(
    subscribeMutedAlertKinds,
    readMutedAlertKinds,
    () => EMPTY_MUTED_SET,
  );
}

export interface AdvisorSignals {
  readonly ripeHerbCount?: number;
  readonly alchemyReady?: boolean;
  readonly unspentDaoPoints?: number;
  readonly claimBoxCount?: number;
  readonly activeAuctionCount?: number;
  readonly sectDutyAvailable?: boolean;
  readonly urgentQuestCount?: number;
  readonly injured?: boolean;
  readonly beastReadyCount?: number;
  readonly formationIssue?: boolean;
  readonly abodeUpkeepShortfall?: boolean;
  readonly unequippedGearSlot?: boolean;
  readonly greatProjectPending?: boolean;
  readonly tribulationReady?: boolean;
}

export interface AdvisorFoldSection {
  readonly id: "warnings" | "opportunities";
  readonly title: string;
  readonly iconUrl: string;
  readonly defaultExpanded: boolean;
  readonly items: readonly HudAlertItem[];
}

/**
 * Projects the server-folded `WorldSummaryView.advisor` (`AdvisorSummaryDto`, `T-109`)
 * directly into `AdvisorSignals`, eliminating all 6 per-tick HUD advisor RPCs.
 */
export function advisorSignalsFromSummary(
  advisor: AdvisorSummaryDto | null | undefined,
): AdvisorSignals {
  if (advisor === null || advisor === undefined) return {};
  return {
    ripeHerbCount: advisor.ripe_herb_count,
    alchemyReady: advisor.alchemy_ready,
    unspentDaoPoints: advisor.unspent_dao_points,
    claimBoxCount: advisor.claim_box_count,
    activeAuctionCount: advisor.active_auction_count,
    sectDutyAvailable: advisor.sect_duty_available,
    urgentQuestCount: advisor.urgent_quest_count,
    injured: advisor.injured,
    beastReadyCount: advisor.beast_ready_count,
    formationIssue: advisor.formation_issue,
    abodeUpkeepShortfall: advisor.abode_upkeep_shortfall,
    unequippedGearSlot: advisor.unequipped_gear_slot,
    greatProjectPending: advisor.great_project_pending,
    tribulationReady: advisor.tribulation_ready,
  };
}

/**
 * Groups server-authored `AdvisorSummaryDto` recommendations into collapsible
 * Warnings and Opportunities sections for `AdvisorFoldPopover` (`T-109`).
 */
export function buildAdvisorFoldSections(
  lang: UiLang,
  player: CharacterView | null,
  advisor: AdvisorSummaryDto | null | undefined,
  mutedKindsOverride?: ReadonlySet<string>,
): readonly AdvisorFoldSection[] {
  const alerts = buildGameplayAdvisorAlerts(
    lang,
    player,
    advisorSignalsFromSummary(advisor),
    mutedKindsOverride,
  );
  const warnings = alerts.filter((a) => a.severity === "blocking" || a.severity === "warning");
  const opportunities = alerts.filter((a) => a.severity === "opportunity");
  return [
    {
      id: "warnings",
      title: uiText(lang, "Urgent & Warnings", "Cảnh Báo Khẩn", "紧急与警示"),
      iconUrl: "/assets/icons/ui/badge_warn_brass.png",
      defaultExpanded: warnings.length > 0,
      items: warnings,
    },
    {
      id: "opportunities",
      title: uiText(lang, "Opportunities & Counsel", "Cơ Duyên & Khuyến Nghị", "机缘与建议"),
      iconUrl: "/assets/icons/ui/badge_star_dao.png",
      defaultExpanded: warnings.length === 0 && opportunities.length > 0,
      items: opportunities,
    },
  ];
}

/** Derives live `AdvisorSignals` from lightweight read-only host DTOs so all 18 alert categories fire in live play. */
export function deriveLiveAdvisorSignals(input: {
  readonly player: CharacterView | null;
  readonly currentAbsSeason: number;
  readonly abode: AbodeDetailView | null;
  readonly dao: DaoDoView | null;
  readonly auction: AuctionDetailView | null;
  readonly quests: QuestsView | null;
  readonly beasts: BeastsDetailView | null;
  readonly place: PlaceDetailView | null;
}): AdvisorSignals {
  const { player, currentAbsSeason, abode, dao, auction, quests, beasts, place } = input;
  const ripeHerbCount = abode?.plots.filter((p) => p.ripe).length ?? 0;
  const activeAuctionCount = auction?.auctions.filter((a) => a.status === "open" || a.open_lots > 0).length ?? 0;
  const urgentQuestCount =
    quests?.active_quests.filter((q) => {
      if (q.status !== "active") return false;
      if (typeof q.timeout_left === "number") return q.timeout_left <= 4;
      return typeof q.deadline_season === "number" && q.deadline_season - currentAbsSeason <= 4;
    }).length ?? 0;
  const beastReadyCount =
    (beasts?.beasts.filter((b) => b.alive !== false && (!b.hatched || b.loyalty < 40)).length ?? 0) +
    (beasts?.colonies.filter((c) => c.population === 0 || (typeof c.breed_target === "number" && c.population >= c.breed_target)).length ?? 0);
  const sectDutyAvailable =
    Boolean(player?.sect_id) &&
    (quests?.board_offers.some((o) => (o.sect_contrib_bonus ?? 0) > 0 || /sect|tong/i.test(o.kind)) ?? (quests?.board_offers.length ?? 0) > 0);
  const alchemyReady = Boolean(abode?.has_abode && (abode.works.some((w) => w.built && /alchemy|furnace|dan/i.test(w.work_id)) || abode.dual_furnace_unlocked));
  const tuViReq = player?.stats.find((s) => s.key === "tu_vi_req")?.total ?? 0;
  return {
    ripeHerbCount,
    alchemyReady,
    unspentDaoPoints: dao?.budget.unspent ?? 0,
    claimBoxCount: auction?.claim_box_count ?? 0,
    activeAuctionCount,
    sectDutyAvailable,
    urgentQuestCount,
    injured: player !== null && typeof player.hp_ratio === "number" && player.hp_ratio < 0.7,
    beastReadyCount,
    abodeUpkeepShortfall: (abode?.unpaid_seasons ?? 0) > 0,
    unequippedGearSlot: player !== null && player.gear.some((g) => g.item_id === null),
    greatProjectPending: Boolean(place?.great_project_id),
    tribulationReady: player !== null && player.realm_index >= 2 && tuViReq > 0 && player.tu_vi >= tuViReq,
  };
}

/** Builds all non-blocking gameplay advisor alerts from live `CharacterView` + optional signals. */
export function buildGameplayAdvisorAlerts(
  lang: UiLang,
  player: CharacterView | null,
  signals: AdvisorSignals = {},
  mutedKindsOverride?: ReadonlySet<string>,
): HudAlertItem[] {
  if (player === null || !player.alive) return [];
  const muted = mutedKindsOverride ?? readMutedAlertKinds();
  const out: HudAlertItem[] = [];

  const pushIfUnmuted = (kind: string, item: HudAlertItem): void => {
    if (!muted.has(kind)) out.push(item);
  };

  // 1. Lifespan waning
  if (player.lifespan_max > 0) {
    const ratio = (player.lifespan_max - player.age) / player.lifespan_max;
    if (ratio <= 0.1) {
      const yearsLeft = Math.max(0, Math.round(player.lifespan_max - player.age));
      const yearsLabel = lang === "vi" ? `${yearsLeft}n` : lang === "zh_CN" ? `${yearsLeft}年` : `${yearsLeft}y`;
      pushIfUnmuted("lifespan", {
        id: "low-lifespan",
        severity: "warning",
        iconKey: "lifespan",
        title: uiText(lang, "Lifespan Waning", "Thọ Nguyên Sắp Cạn", "寿元将尽"),
        summary: yearsLabel,
        targetWindow: "character",
        targetSubject: player.person_id,
        targetSection: "lifespan",
      });
    }
  }

  // 2. Health & injury
  const hpStat = player.stats.find((s) => s.key === "hp" || s.key === "hp_ratio");
  if (signals.injured === true || (typeof player.hp_ratio === "number" && player.hp_ratio < 0.7) || (hpStat !== undefined && hpStat.key === "hp_ratio" && hpStat.total < 0.7)) {
    pushIfUnmuted("health", {
      id: "advisor-injury",
      severity: "warning",
      iconKey: "injury",
      title: uiText(lang, "Wounded — Needs Healing", "Bị Thương — Cần Trị Liệu", "身负伤势——需疗伤"),
      summary: uiText(lang, "Recover or take healing pills before combat.", "Hồi phục hoặc dùng đan trị thương trước khi đấu pháp.", "战斗前请疗伤或服药恢复。"),
      targetWindow: "character",
      targetSubject: player.person_id,
    });
  }

  // 3. Pill toxicity (dan_doc)
  if (player.dan_doc >= 50) {
    pushIfUnmuted("toxicity", {
      id: "advisor-toxicity",
      severity: "warning",
      iconKey: "dan_doc",
      title: uiText(lang, "High Pill Toxicity", "Đan Độc Tích Tụ Cao", "丹毒积聚偏高"),
      summary: `${Math.round(player.dan_doc)}%`,
      targetWindow: "character",
      targetSubject: player.person_id,
    });
  }

  // 4. Heart demon (tam_ma)
  if (player.tam_ma >= 45) {
    pushIfUnmuted("heart_demon", {
      id: "advisor-heart-demon",
      severity: "warning",
      iconKey: "heart_demon",
      title: uiText(lang, "Heart Demon Unrest", "Tâm Ma Bất Ổn", "心魔躁动"),
      summary: `${Math.round(player.tam_ma)}%`,
      targetWindow: "character",
      targetSubject: player.person_id,
    });
  }

  // 5. Breakthrough / bottleneck readiness
  const tuViReq = player.stats.find((s) => s.key === "tu_vi_req")?.total ?? 0;
  if (tuViReq > 0 && player.tu_vi >= tuViReq) {
    pushIfUnmuted("breakthrough", {
      id: "advisor-breakthrough",
      severity: "opportunity",
      iconKey: "bottleneck",
      title: uiText(lang, "Breakthrough Bottleneck Ready", "Đủ Tu Vi Đột Phá", "修为圆满可破境"),
      summary: uiText(lang, "Open Character to prepare pills and attempt Breakthrough.", "Mở Nhân vật để chuẩn bị đan dược và Đột phá.", "打开人物面板准备丹药并尝试突破。"),
      targetWindow: "character",
      targetSubject: player.person_id,
      targetSection: "cultivation",
    });
  }

  // 6. Spirit field & ripe herbs
  if ((signals.ripeHerbCount ?? 0) > 0) {
    pushIfUnmuted("field", {
      id: "advisor-ripe-herbs",
      severity: "opportunity",
      iconKey: "harvest",
      title: uiText(lang, `Ripe Spirit Herbs (${signals.ripeHerbCount})`, `Linh Thảo Đã Chín (${signals.ripeHerbCount})`, `灵草成熟可采 (${signals.ripeHerbCount})`),
      targetWindow: "abode",
    });
  }

  // 7. Alchemy ready
  if (signals.alchemyReady === true) {
    pushIfUnmuted("alchemy", {
      id: "advisor-alchemy",
      severity: "opportunity",
      iconKey: "alchemy",
      title: uiText(lang, "Alchemy Furnace Ready", "Lò Đan Sẵn Sàng", "炼丹炉已就绪"),
      targetWindow: "abode",
    });
  }

  // 8. Abode upkeep shortfall
  if (signals.abodeUpkeepShortfall === true) {
    pushIfUnmuted("abode", {
      id: "advisor-abode-upkeep",
      severity: "warning",
      iconKey: "abode",
      title: uiText(lang, "Abode Upkeep Shortfall", "Thiếu Phí Duy Trì Động Phủ", "洞府维护费不足"),
      targetWindow: "abode",
    });
  }

  // 9. Auctions
  if ((signals.activeAuctionCount ?? 0) > 0) {
    pushIfUnmuted("market_auction", {
      id: "advisor-auction",
      severity: "opportunity",
      iconKey: "auction",
      title: uiText(lang, `Active Auctions (${signals.activeAuctionCount})`, `Đấu Giá Đang Mở (${signals.activeAuctionCount})`, `拍卖会开启 (${signals.activeAuctionCount})`),
      targetWindow: "auction",
    });
  }

  // 10. Claim box
  if ((signals.claimBoxCount ?? 0) > 0) {
    pushIfUnmuted("claim_box", {
      id: "advisor-claim-box",
      severity: "opportunity",
      iconKey: "claim_box",
      title: uiText(lang, `Auction Claim Box (${signals.claimBoxCount})`, `Hòm Nhận Đấu Giá (${signals.claimBoxCount})`, `待领拍品 (${signals.claimBoxCount})`),
      targetWindow: "auction",
    });
  }

  // 11. Spirit beasts & colonies
  if ((signals.beastReadyCount ?? 0) > 0) {
    pushIfUnmuted("companion", {
      id: "advisor-companion",
      severity: "opportunity",
      iconKey: "beast",
      title: uiText(lang, `Companion Action Ready (${signals.beastReadyCount})`, `Linh Thú / Trùng Cần Chăm (${signals.beastReadyCount})`, `灵兽/虫群待处理 (${signals.beastReadyCount})`),
      targetWindow: "beasts",
    });
  }

  // 12. Formation diagram issues
  const hasFormationWarning =
    signals.formationIssue === true ||
    (player.preflight?.warning_count ?? 0) > 0 ||
    (player.preflight?.error_count ?? 0) > 0;
  if (hasFormationWarning) {
    const formationSummary =
      player.preflight?.clock_conflict_summaries?.[0] ?? player.preflight?.stat_override_summaries?.[0];
    pushIfUnmuted("formation", {
      id: "advisor-formation",
      severity: "warning",
      iconKey: "formation",
      title: uiText(lang, "Formation Preset Needs Attention", "Trận Đồ Chiến Đấu Cần Kiểm Tra", "斗法阵图需调整"),
      ...(formationSummary !== undefined ? { summary: formationSummary } : {}),
      targetWindow: "fight",
    });
  }

  // 13. Dao Do unspent points
  if ((signals.unspentDaoPoints ?? 0) > 0) {
    pushIfUnmuted("dao", {
      id: "advisor-dao-points",
      severity: "opportunity",
      iconKey: "dao_do",
      title: uiText(lang, `Unspent Đạo Đồ Points (${signals.unspentDaoPoints})`, `Điểm Đạo Đồ Chưa Dùng (${signals.unspentDaoPoints})`, `未分配道图点数 (${signals.unspentDaoPoints})`),
      targetWindow: "dao_do",
    });
  }

  // 14. Heavenly Tribulation readiness
  if (signals.tribulationReady === true || (player.realm_index >= 2 && tuViReq > 0 && player.tu_vi >= tuViReq)) {
    pushIfUnmuted("tribulation", {
      id: "advisor-tribulation",
      severity: "warning",
      iconKey: "tribulation",
      title: uiText(lang, "Heavenly Tribulation Approaches", "Thiên Kiếp Sắp Giáng Lâm", "天劫将至"),
      targetWindow: "tribulation",
    });
  }

  // 15. Sect duties
  if (signals.sectDutyAvailable === true && player.sect_id !== null) {
    pushIfUnmuted("sect", {
      id: "advisor-sect-duty",
      severity: "opportunity",
      iconKey: "sect",
      title: uiText(lang, "Sect Duties Available", "Có Công Vụ Tông Môn", "宗门差事可接"),
      targetWindow: "sect",
      targetSubject: player.sect_id,
    });
  }

  // 16. Quest deadlines
  if ((signals.urgentQuestCount ?? 0) > 0) {
    pushIfUnmuted("quest", {
      id: "advisor-quest-deadline",
      severity: "warning",
      iconKey: "quest",
      title: uiText(lang, `Quest Deadlines (${signals.urgentQuestCount})`, `Nhiệm Vụ Sắp Hết Hạn (${signals.urgentQuestCount})`, `任务即将到期 (${signals.urgentQuestCount})`),
      targetWindow: "quests",
    });
  }

  // 17. Gear & Natal Treasure
  const gearList = player.gear ?? [];
  const emptyGear = signals.unequippedGearSlot === true || gearList.some((g) => g.item_id === null);
  if (emptyGear && gearList.length > 0 && signals.unequippedGearSlot === true) {
    pushIfUnmuted("gear", {
      id: "advisor-gear",
      severity: "opportunity",
      iconKey: "gear",
      title: uiText(lang, "Equipment Slot Open", "Còn Ô Pháp Bảo Trống", "法宝栏位尚有空缺"),
      targetWindow: "inventory",
    });
  }

  // 18. Spirit stone reserves / Great project
  if (player.balance_lt < 15) {
    pushIfUnmuted("money", {
      id: "advisor-low-stones",
      severity: "warning",
      iconKey: "money",
      title: uiText(lang, "Low Spirit Stone Reserves", "Linh Thạch Dự Trữ Thấp", "灵石储备偏低"),
      summary: `${Math.floor(player.balance_lt)} LT`,
      targetWindow: "market",
    });
  }
  if (signals.greatProjectPending === true) {
    pushIfUnmuted("great_project", {
      id: "advisor-great-project",
      severity: "opportunity",
      iconKey: "great_project",
      title: uiText(lang, "Great Project Awaiting Funding", "Đại Công Trình Cần Đóng Góp", "奇观工程待出资"),
      targetWindow: "provinces",
    });
  }

  return out;
}
