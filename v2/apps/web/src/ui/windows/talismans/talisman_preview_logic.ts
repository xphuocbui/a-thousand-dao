/**
 * Pure zero-JSX preview breakdown & Phù Bảo seal confirmation helpers for Talismans (`talismans/`).
 *
 * Mirrors `assets/data/crafting_talismans.json` formulas for:
 * - Step-by-step `Success Chance` breakdown tooltip
 * - Step-by-step `Ink Cost` breakdown tooltip + `ink_fail_refund`
 * - `xp_fail` & `expected_yield` float
 * - `ConfirmSealModal` before -> after table, worst risk banner & 7 stop triggers
 */

import type { CharacterView, ItemCardDto, TalismanItemDto, TalismanPatternDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { uiText } from "../../components/panel_styles.js";
import { readCharacterStat } from "../refining/refining_preview_logic.js";

export interface TalismanBreakdownStep {
  readonly label: string;
  readonly value: string;
}

export interface TalismanDetailedPreview {
  readonly successPct: number;
  readonly inkCostLt: number;
  readonly inkFailRefundLt: number;
  readonly stonesBeforeLt: number;
  readonly stonesAfterLt: number;
  readonly expectedYield: number;
  readonly xpSuccess: number;
  readonly xpFail: number;
  readonly successBreakdown: readonly TalismanBreakdownStep[];
  readonly inkBreakdown: readonly TalismanBreakdownStep[];
}

export interface TalismanCrafterStats {
  readonly facilityLabel: string;
  readonly skillLevel: number;
  readonly skillMaxLevel: number;
  readonly skillXp: number;
  readonly skillNextXp: number;
  readonly soul: number;
  readonly waterPurity: number;
  readonly focusPct: number;
  readonly stonesLt: number;
  readonly ageYears: number;
  readonly lifespanMaxYears: number;
  readonly altarLevel: number;
  readonly hasCalligrapher: boolean;
}

/** Reads live Talisman crafter stats from `CharacterView` with honest defaults when fields are absent. */
export function deriveTalismanCrafterStats(charView: CharacterView | null | undefined): TalismanCrafterStats {
  const skillLevel = Math.max(0, Math.min(9, Math.floor(readCharacterStat(charView, ["phu_luc", "phu_luc_level", "talisman_level"], 0))));
  const skillXp = Math.max(0, Math.round(readCharacterStat(charView, ["phu_luc_xp"], 0)));
  const soul = Math.max(0, Math.round(readCharacterStat(charView, ["than_hon", "soul", "divine_sense"], 50)));
  const waterPurity = Math.max(0, Math.round(readCharacterStat(charView, ["thuy_purity", "el_thuy_purity", "water_purity"], 20)));
  const focusPct = Math.max(10, Math.min(150, Math.round(readCharacterStat(charView, ["focus_yield_pct", "cult_focus_pct"], 100))));
  const hasCalligrapher = charView?.traits.some((t) => t.id.toLowerCase().includes("calligrapher") || t.id.toLowerCase().includes("thu_phap")) ?? false;
  return {
    facilityLabel: "Portable Brush",
    skillLevel,
    skillMaxLevel: 9,
    skillXp,
    skillNextXp: 100,
    soul,
    waterPurity,
    focusPct,
    stonesLt: Math.max(0, Math.floor(charView?.balance_lt ?? 0)),
    ageYears: charView?.age ?? 20,
    lifespanMaxYears: charView?.lifespan_max ?? 120,
    altarLevel: 0,
    hasCalligrapher,
  };
}

/** Computes detailed step-by-step Draw Preview metrics matching `crafting_talismans.json`. */
export function computeTalismanDetailedPreview(params: {
  readonly baseInkCostLt: number;
  readonly baseXpSuccess: number;
  readonly yieldBase: number;
  readonly isPhuBao: boolean;
  readonly minLevel: number;
  readonly zeroBasedTier: number;
  readonly crafter: TalismanCrafterStats;
  readonly lang: UiLang;
}): TalismanDetailedPreview {
  const tierIdx = Math.max(0, Math.min(4, Math.trunc(params.zeroBasedTier)));
  const diff = 40 + tierIdx * 10;
  const baseOdds = 50;
  const skillBonus = (params.crafter.skillLevel - params.minLevel) * 6;
  const soulBonus = Math.round((params.crafter.soul - 50) * 0.2 * 10) / 10;
  const waterBonus = Math.round(params.crafter.waterPurity * 0.08 * 10) / 10;
  const altarBonus = params.crafter.altarLevel * 4;
  const tierPenalty = Math.round((diff - 40) * 0.6 * 10) / 10;
  const rawSucc = baseOdds + skillBonus + soulBonus + waterBonus + altarBonus - tierPenalty;
  const successPct = Math.max(5, Math.min(95, Math.round(rawSucc * 10) / 10));

  const waterCutFrac = Math.min(0.5, params.crafter.waterPurity * 0.0025 + params.crafter.altarLevel * 0.03);
  const inkCostLt = Math.max(1, Math.ceil(params.baseInkCostLt * (1 - waterCutFrac)));
  const inkFailRefundLt = params.crafter.hasCalligrapher ? Math.floor(inkCostLt * 0.5) : 0;
  const expectedYield = params.isPhuBao
    ? 1.0
    : Math.round((Math.max(1, params.yieldBase) + Math.min(1.0, params.crafter.altarLevel * 0.12 + successPct / 220)) * 100) / 100;
  const xpSuccess = Math.max(1, Math.round(params.baseXpSuccess));
  const xpFail = Math.max(1, Math.round(xpSuccess * 0.5));

  const successBreakdown: TalismanBreakdownStep[] = [
    { label: uiText(params.lang, "Base odds", "Tỷ lệ gốc", "基础成功率"), value: `${baseOdds}%` },
    { label: uiText(params.lang, `Phù Đạo Lv.${params.crafter.skillLevel} vs req ${params.minLevel}`, `Phù Đạo C${params.crafter.skillLevel} so với ${params.minLevel}`, `符道 ${params.crafter.skillLevel} 对比需求 ${params.minLevel}`), value: `${skillBonus >= 0 ? "+" : ""}${skillBonus}%` },
    { label: uiText(params.lang, `Soul (${params.crafter.soul})`, `Thần Hồn (${params.crafter.soul})`, `神魂（${params.crafter.soul}）`), value: `${soulBonus >= 0 ? "+" : ""}${soulBonus.toFixed(1)}%` },
    { label: uiText(params.lang, `Water purity (${params.crafter.waterPurity})`, `Thủy căn (${params.crafter.waterPurity})`, `水灵根（${params.crafter.waterPurity}）`), value: `+${waterBonus.toFixed(1)}%` },
    ...(altarBonus > 0 ? [{ label: uiText(params.lang, `Talisman Altar Lv.${params.crafter.altarLevel}`, `Phù Án C${params.crafter.altarLevel}`, `符案 ${params.crafter.altarLevel}级`), value: `+${altarBonus}%` }] : []),
    { label: uiText(params.lang, `Tier T${tierIdx} difficulty (${diff})`, `Độ khó bậc T${tierIdx} (${diff})`, `T${tierIdx} 难度（${diff}）`), value: `-${tierPenalty.toFixed(1)}%` },
  ];

  const inkBreakdown: TalismanBreakdownStep[] = [
    { label: uiText(params.lang, `Base ink (T${tierIdx})`, `Chu sa gốc (T${tierIdx})`, `基础朱砂（T${tierIdx}）`), value: `${params.baseInkCostLt} LT` },
    { label: uiText(params.lang, `Water/Altar cut`, `Giảm Thủy căn/Phù Án`, `水灵根/符案减免`), value: `-${Math.round(waterCutFrac * 100)}%` },
    ...(inkFailRefundLt > 0 ? [{ label: uiText(params.lang, "Calligrapher fail refund", "Hoàn trả khi hỏng", "绘符失败返还"), value: `${inkFailRefundLt} LT` }] : []),
  ];

  return {
    successPct,
    inkCostLt,
    inkFailRefundLt,
    stonesBeforeLt: params.crafter.stonesLt,
    stonesAfterLt: params.crafter.stonesLt - inkCostLt,
    expectedYield,
    xpSuccess,
    xpFail,
    successBreakdown,
    inkBreakdown,
  };
}

export interface SealConfirmPreview {
  readonly tier: number;
  readonly seasons: number;
  readonly artName: string;
  readonly elementName: string;
  readonly ageBefore: number;
  readonly ageAfter: number;
  readonly lifespanAfter: number;
  readonly stonesBefore: number;
  readonly stonesAfter: number;
  readonly inkLt: number;
  readonly materialStacks: number;
  readonly vStruct: number;
  readonly vReq: number;
  readonly successPct: number;
  readonly cPb: number;
  readonly mPb: number;
  readonly xpSuccess: number;
  readonly xpFail: number;
  readonly exhaustionPenaltyPct: number;
  readonly exhaustionSuccessSeasons: number;
  readonly exhaustionFailSeasons: number;
  readonly stopTriggers: readonly string[];
}

/** Builds structured before/after confirmation data for `TalismanConfirmSealModal`. */
export function buildSealConfirmPreview(params: {
  readonly tier: number;
  readonly artName: string;
  readonly elementName: string;
  readonly selectedMaterials: readonly ItemCardDto[];
  readonly crafter: TalismanCrafterStats;
  readonly lang: UiLang;
}): SealConfirmPreview {
  const t = Math.max(3, Math.min(5, Math.trunc(params.tier)));
  const idx = t - 3;
  const seasonsTable = [2, 3, 4];
  const seasons = seasonsTable[idx] ?? 2;
  const vReqTable = [1200, 6400, 36000];
  const vReq = vReqTable[idx] ?? 1200;
  const vStruct = params.selectedMaterials.reduce((acc, m) => acc + Math.max(0, m.value_lt), 0);
  const inkLt = Math.max(1, Math.ceil(vReq * 0.35));
  const mPbTable = [45.0, 62.0, 80.0];
  const mPb = mPbTable[idx] ?? 45.0;
  const cPb = Math.min(4.5, Math.max(3.0, 2.8 + idx * 0.25));
  const xpBaseTable = [180, 260, 420];
  const xpSuccess = xpBaseTable[idx] ?? 180;
  const xpFail = Math.round(xpSuccess * 0.5);
  const successPct = Math.max(10, Math.min(92, Math.round(52 + (params.crafter.skillLevel - 5) * 6 - idx * 8)));
  const ageBefore = Math.round(params.crafter.ageYears * 100) / 100;
  const ageAfter = Math.round((params.crafter.ageYears + seasons * 0.25) * 100) / 100;

  return {
    tier: t,
    seasons,
    artName: params.artName,
    elementName: params.elementName,
    ageBefore,
    ageAfter,
    lifespanAfter: Math.max(0, Math.round((params.crafter.lifespanMaxYears - ageAfter) * 10) / 10),
    stonesBefore: params.crafter.stonesLt,
    stonesAfter: params.crafter.stonesLt - inkLt,
    inkLt,
    materialStacks: params.selectedMaterials.length,
    vStruct,
    vReq,
    successPct,
    cPb,
    mPb,
    xpSuccess,
    xpFail,
    exhaustionPenaltyPct: -30,
    exhaustionSuccessSeasons: 4,
    exhaustionFailSeasons: 2,
    stopTriggers: [
      uiText(params.lang, "Life-threatening combat ambush or duel challenge.", "Bị phục kích sinh tử hoặc khiêu chiến.", "遭遇生死截杀或决斗挑战。"),
      uiText(params.lang, "Fatal injury, severe pill toxicity, or Heart-Demon spike.", "Trọng thương, đan độc bùng phát hoặc Tâm Ma tăng vọt.", "重伤、丹毒爆发或心魔骤升。"),
      uiText(params.lang, "Abode eviction or unpaid upkeep confiscation.", "Mất động phủ do nợ phí duy trì.", "洞府欠费被收回。"),
      uiText(params.lang, "Sect expulsion, summons, or mandatory war decree.", "Tông môn triệu tập hoặc biến cố lớn.", "宗门急召、逐出或战事命令。"),
      uiText(params.lang, "Lifespan drops below 1 year remaining.", "Thọ nguyên còn dưới 1 năm.", "寿元不足一年。"),
      uiText(params.lang, "Manual Cancel Sealing action from Z5 or Talisman Desk.", "Người chơi chủ động hủy phong ấn.", "玩家主动取消封印。"),
      uiText(params.lang, "World calamity milestone requiring immediate decision.", "Đại kiếp thiên hạ cần quyết sách ngay.", "天下大劫需即刻决断。"),
    ],
  };
}

/** Filters eligible non-bound crafting materials for the Draw tab Manual Material Picker. */
export function filterEligibleTalismanMaterials(items: readonly ItemCardDto[]): readonly ItemCardDto[] {
  return items.filter((it) => {
    if (it.bound || it.reserved || it.consigned || it.lost) return false;
    if (!Number.isFinite(it.qty) || it.qty <= 0) return false;
    return it.kind.trim().toLowerCase() === "material" && (it.template_id ?? "") !== "linh_thach_khoang";
  });
}

/** Summarizes pouch snapshot counts for `PouchSnapshotCard`. */
export function buildPouchSnapshot(
  ownedTalismans: readonly TalismanItemDto[],
  ownedQualifyingMatLt: number,
): {
  readonly stacks: number;
  readonly totalCharges: number;
  readonly slottedCount: number;
  readonly phuBaoCount: number;
  readonly qualifyingMatLt: number;
} {
  let totalCharges = 0;
  let slottedCount = 0;
  let phuBaoCount = 0;
  for (const t of ownedTalismans) {
    totalCharges += Math.max(0, t.charges) * Math.max(1, Math.round(t.qty || 1));
    if (t.slotted) slottedCount += 1;
    if (t.is_phu_bao) phuBaoCount += 1;
  }
  return {
    stacks: ownedTalismans.length,
    totalCharges,
    slottedCount,
    phuBaoCount,
    qualifyingMatLt: ownedQualifyingMatLt,
  };
}

/** Formats a single tooltip body string from breakdown steps. */
export function formatTalismanBreakdownText(steps: readonly TalismanBreakdownStep[]): string {
  return steps.map((s) => `${s.label}: ${s.value}`).join("\n");
}

/** Builds a concise card-level hover tooltip description for Arsenal pattern cards. */
export function buildPatternCardTooltipBody(pat: TalismanPatternDto, elemLabel: string, tierText: string, lang: UiLang): string {
  const kind = pat.is_phu_bao
    ? uiText(lang, "Phù Bảo Seal Pattern", "Đồ Phổ Phù Bảo", "符宝封印图谱")
    : pat.is_combat_slottable
      ? uiText(lang, "Combat Belt Talisman", "Chiến Phù Đeo Thắt Lưng", "战斗槽位符箓")
      : uiText(lang, "Utility Talisman", "Phù Hành Tẩu", "奇用符箓");
  return `${elemLabel} · ${tierText} · ${kind} · ${pat.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Chưa học", "未解锁")} · ${uiText(lang, `Min Phù Đạo Lv.${pat.min_level}`, `Phù Đạo tối thiểu C${pat.min_level}`, `最低符道 ${pat.min_level}级`)}`;
}
