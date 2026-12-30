/**
 * Pure zero-JSX draw-quote and Phù Bảo seal helpers for Talismans (`talismans/`, `T-048`).
 *
 * Every odds, ink, XP, yield and seal number comes from the server's `TalismanPatternDto`,
 * `CrafterVenueQuoteDto` and `PhuBaoTierQuoteDto`. The server quotes a scaled pattern at the
 * highest tier the drawer's realm allows; a lower tier takes its material floor and XP from the
 * shipped config tables, its ink from the shipped value scale, and shows the quoted odds as a
 * minimum, because a lower tier is only ever easier.
 */

import type {
  CharacterView,
  Command,
  CrafterVenueQuoteDto,
  ItemCardDto,
  PhuBaoTierQuoteDto,
  TalismanItemDto,
  TalismanPatternDto,
} from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { formatNum, uiText } from "../../components/panel_styles.js";
import {
  formatFacilityLabel,
  readCharacterStat,
  resolveMaterialRarity,
  summarizeSlottedMaterials,
  type SlottedMaterialSummary,
} from "../refining/refining_preview_logic.js";
import type { CraftRunRequest } from "../refining/craft_outcome.js";
import { NEUTRAL_MATERIAL_TEMPLATES, formatTalismanElementLabel, type TalismanCatalogConfig } from "./talisman_helpers.js";

export type TalismanFxCue = "seal_glow" | "talisman";
export type TalismanSfxCue = "craft_talisman" | "sfx_talisman_brush_seal";
/** Posts talisman commands and shows the server's structured outcome. */
export type RunTalismanAction = (request: CraftRunRequest<TalismanFxCue, TalismanSfxCue>) => Promise<void>;

export interface TalismanBreakdownStep {
  readonly label: string;
  readonly value: string;
}

export interface TalismanCrafterStats {
  /** True when the values come from the server's `CrafterVenueQuoteDto`. */
  readonly quoted: boolean;
  readonly facilityKind: string;
  readonly facilityLevel: number;
  readonly skillLevel: number;
  readonly skillMaxLevel: number;
  readonly skillXp: number;
  /** XP needed for the next level, or `0` at the maximum level. */
  readonly skillNextXp: number;
  readonly soul: number;
  readonly waterPurity: number;
  readonly focusPct: number;
  readonly stonesLt: number;
  readonly ageYears: number;
  readonly lifespanMaxYears: number;
  readonly altarLevel: number;
  readonly altarSuccessPts: number;
  readonly hallSuccessPts: number;
  readonly inkCutPct: number | null;
  readonly critPct: number | null;
  readonly hasCalligrapher: boolean;
}

const finite = (n: number): number => (Number.isFinite(n) ? n : 0);
const round1 = (n: number): number => Math.round(n * 10) / 10;

/** Reads crafter stats from the server venue quote, with `CharacterView` only for age and purse. */
export function deriveTalismanCrafterStats(
  charView: CharacterView | null | undefined,
  venue?: CrafterVenueQuoteDto | null,
): TalismanCrafterStats {
  const purse = {
    stonesLt: Math.max(0, Math.floor(charView?.balance_lt ?? 0)),
    ageYears: charView?.age ?? 0,
    lifespanMaxYears: charView?.lifespan_max ?? 0,
  };
  if (venue !== null && venue !== undefined) {
    return {
      ...purse,
      quoted: true,
      facilityKind: venue.facility_kind,
      facilityLevel: venue.facility_kind === "sect_hall" ? venue.sect_hall_level : venue.home_work_level,
      skillLevel: venue.skill_level,
      skillMaxLevel: venue.skill_max_level,
      skillXp: Math.max(0, Math.floor(finite(venue.skill_xp))),
      skillNextXp: Math.max(0, Math.round(finite(venue.skill_next_xp))),
      soul: Math.round(finite(venue.than_hon)),
      waterPurity: Math.round(finite(venue.thuy_purity)),
      focusPct: Math.max(0, Math.min(100, Math.round(finite(venue.focus_remaining_pct)))),
      altarLevel: venue.home_work_level,
      altarSuccessPts: finite(venue.home_work_success_pts),
      hallSuccessPts: finite(venue.sect_hall_success_pts),
      inkCutPct: finite(venue.water_ink_cut_pct),
      critPct: finite(venue.p_crit_pct),
      hasCalligrapher: venue.has_calligrapher,
    };
  }
  const stat = (keys: readonly string[]): number => Math.max(0, Math.round(readCharacterStat(charView, keys, 0)));
  return {
    ...purse,
    quoted: false,
    facilityKind: "portable",
    facilityLevel: 0,
    skillLevel: Math.min(9, stat(["phu_luc", "phu_luc_level", "talisman_level"])),
    skillMaxLevel: 9,
    skillXp: stat(["phu_luc_xp"]),
    skillNextXp: 0,
    soul: stat(["than_hon", "soul", "divine_sense"]),
    waterPurity: stat(["thuy_purity", "el_thuy_purity", "water_purity"]),
    focusPct: 100,
    altarLevel: 0,
    altarSuccessPts: 0,
    hallSuccessPts: 0,
    inkCutPct: null,
    critPct: null,
    hasCalligrapher: charView?.traits.some((t) => t.id.toLowerCase().includes("calligrapher")) ?? false,
  };
}

/** Localized facility name for the desk header. */
export function formatTalismanFacility(crafter: TalismanCrafterStats, lang: UiLang): string {
  if (crafter.facilityKind === "portable") return uiText(lang, "Portable Brush", "Bút Phù Di Động", "便携符笔");
  return formatFacilityLabel(crafter.facilityKind, crafter.facilityLevel, lang);
}

/** Server-backed numbers for drawing one pattern at one tier. `null` means "not quoted". */
export interface TalismanDrawQuote {
  /** Zero-based tier (`0..=4`) sent on the wire. */
  readonly tier: number;
  readonly tierOk: boolean;
  /** True when this is the exact tier the server quoted. */
  readonly exact: boolean;
  readonly oddsPct: number | null;
  readonly inkLt: number | null;
  readonly inkFailRefundLt: number;
  readonly vMatReq: number;
  readonly minRarity: number;
  readonly requiredSkill: number;
  readonly expectedYield: number | null;
  readonly xpSuccess: number;
  readonly xpFail: number;
}

const at = (table: readonly number[], idx: number, fallback: number): number =>
  table[Math.min(idx, table.length - 1)] ?? fallback;

/** Highest tier the drawer may pick for a pattern, which is also the tier the server quotes. */
export function quotedDrawTier(pattern: Pick<TalismanPatternDto, "is_scaled" | "tier" | "max_tier">, realmIndex: number): number {
  return pattern.is_scaled
    ? Math.max(0, Math.min(pattern.max_tier, Math.trunc(realmIndex)))
    : Math.max(0, pattern.tier);
}

/** Resolves the draw quote for a pattern and tier from the server's per-pattern quote. */
export function resolveTalismanDrawQuote(params: {
  readonly pattern: TalismanPatternDto;
  readonly tier: number;
  readonly realmIndex: number;
  readonly config: TalismanCatalogConfig;
}): TalismanDrawQuote {
  const { pattern, config } = params;
  const quoteTier = quotedDrawTier(pattern, params.realmIndex);
  const tier = pattern.is_scaled ? Math.max(0, Math.min(pattern.max_tier, Math.trunc(params.tier))) : quoteTier;
  const exact = tier === quoteTier;
  const scaleRatio = at(config.valueScale, tier, 1) / Math.max(1e-9, at(config.valueScale, quoteTier, 1));
  const ink = pattern.ink_cost_lt ?? null;
  const refund = pattern.ink_fail_refund_lt ?? 0;
  const tableXp = at(config.xpBaseTable, tier, 0);
  return {
    tier,
    tierOk: tier <= quoteTier,
    exact,
    oddsPct: pattern.draw_odds_pct ?? null,
    inkLt: ink === null ? null : exact ? ink : Math.max(1, Math.ceil(ink * scaleRatio)),
    inkFailRefundLt: exact ? refund : Math.floor(refund * scaleRatio),
    vMatReq: exact && typeof pattern.v_mat_req === "number" ? pattern.v_mat_req : at(config.vMatTable, tier, 0),
    minRarity: exact && typeof pattern.min_rarity === "number" ? pattern.min_rarity : at(config.minRarityTable, tier, 1),
    requiredSkill: pattern.is_scaled ? Math.max(pattern.min_level, at(config.minLevelByTier, tier, 0)) : pattern.min_level,
    expectedYield: pattern.expected_yield ?? null,
    xpSuccess: exact && typeof pattern.xp_success === "number" ? pattern.xp_success : tableXp,
    xpFail: exact && typeof pattern.xp_fail === "number" ? pattern.xp_fail : Math.floor(tableXp * config.failXpFraction + 0.5),
  };
}

/** First reason the server would refuse this draw, or `null` when the commit is valid. */
export function drawBlockReason(params: {
  readonly pattern: TalismanPatternDto | null;
  readonly quote: TalismanDrawQuote | null;
  readonly crafter: TalismanCrafterStats;
  readonly materialValueLt: number;
  /** Hand-picked units below the tier's rarity floor. */
  readonly tooCommon?: number;
  readonly lang: UiLang;
}): string | null {
  const { pattern, quote, crafter, materialValueLt, lang } = params;
  if (pattern === null || quote === null) return uiText(lang, "Select a talisman pattern to begin.", "Chọn phù đồ để bắt đầu.", "请选择一种符图。");
  if (pattern.is_phu_bao) return uiText(lang, "Phù Bảo are sealed at the Sealing Bench below.", "Phù Bảo được phong ấn tại Đài Phong Ấn bên dưới.", "符宝请在下方封印台封印。");
  if (!pattern.known) return uiText(lang, "Pattern locked — study its scroll first.", "Phù đồ chưa mở — cần lĩnh ngộ quyển phù trước.", "符图未解锁——请先研习对应符图。");
  if (!quote.tierOk) return uiText(lang, `Your realm is too low to draw T${quote.tier}.`, `Cảnh giới chưa đủ để họa T${quote.tier}.`, `境界不足，无法绘制 T${quote.tier}。`);
  if (crafter.skillLevel < quote.requiredSkill) {
    return uiText(lang, `Needs Phù Đạo Lv.${quote.requiredSkill} (you have ${crafter.skillLevel}).`, `Cần Phù Đạo C${quote.requiredSkill} (hiện C${crafter.skillLevel}).`, `需符道 ${quote.requiredSkill} 级（当前 ${crafter.skillLevel} 级）。`);
  }
  if ((params.tooCommon ?? 0) > 0) {
    return uiText(lang, `Picked materials must be rarity ${quote.minRarity} or higher.`, `Nguyên liệu đã chọn phải từ phẩm ${quote.minRarity} trở lên.`, `所选材料须为 ${quote.minRarity} 阶及以上。`);
  }
  if (materialValueLt < quote.vMatReq) {
    return uiText(
      lang,
      `Requires ${quote.vMatReq} LT in rarity >= ${quote.minRarity} materials (you have ${materialValueLt} LT).`,
      `Cần ${quote.vMatReq} LT nguyên liệu phẩm >= ${quote.minRarity} (hiện có ${materialValueLt} LT).`,
      `需要至少 ${quote.vMatReq} 灵石的 ${quote.minRarity} 阶及以上材料（当前 ${materialValueLt} 灵石）。`,
    );
  }
  if (quote.inkLt !== null && quote.exact && crafter.stonesLt < quote.inkLt) {
    return uiText(lang, `Not enough Spirit Stones for ink (need ${formatNum(quote.inkLt, 0)} LT).`, `Không đủ Linh Thạch mua chu sa (cần ${formatNum(quote.inkLt, 0)} LT).`, `灵石不足以购置朱砂（需 ${formatNum(quote.inkLt, 0)} 灵石）。`);
  }
  return null;
}

const BASE_ELEMENTS: ReadonlySet<string> = new Set(["kim", "moc", "thuy", "hoa", "tho"]);

/**
 * Warns when a base-element pattern has no matching material or single-element herb in the bag.
 * The server sends no catalyst quote, and it also accepts variant parents and multi-element
 * herbs, so this never blocks the commit and stays silent when an element is unknown. A material
 * saved without its own element takes its template's, as the server does.
 */
export function catalystWarning(
  element: string,
  items: readonly ItemCardDto[] | undefined,
  lang: UiLang,
  materialElementsById?: ReadonlyMap<string, string>,
): string | null {
  const need = element.trim().toLowerCase();
  if (items === undefined || !BASE_ELEMENTS.has(need)) return null;
  const covered = items.some((it) => {
    if (it.qty <= 0 || it.bound || it.reserved || it.consigned || it.lost || it.planted) return false;
    if (it.kind !== "material" && it.kind !== "herb") return false;
    const own = (it.element ?? "").trim().toLowerCase();
    if (own.length > 0) return own === need;
    if (it.kind === "herb") return true;
    const template = (it.template_id ?? "").trim().toLowerCase();
    const catalogued = materialElementsById?.get(template);
    return catalogued !== undefined ? catalogued === need : !NEUTRAL_MATERIAL_TEMPLATES.has(template);
  });
  if (covered) return null;
  const label = formatTalismanElementLabel(need, lang);
  return uiText(
    lang,
    `Needs a ${label} material or herb as catalyst; you carry no ${label} material.`,
    `Cần nguyên liệu hoặc linh dược hệ ${label} làm dẫn; hành trang chưa có nguyên liệu hệ ${label}.`,
    `需${label}属性的材料或灵药作引物；行囊中没有${label}材料。`,
  );
}

/** Why the last draw cannot be repeated with live inventory and level, or `null` when it can. */
export function drawAgainBlockReason(params: {
  readonly command: Command | undefined;
  readonly patterns: readonly TalismanPatternDto[];
  readonly realmIndex: number;
  readonly config: TalismanCatalogConfig;
  readonly crafter: TalismanCrafterStats;
  readonly ownedDrawMaterialLt: (minRarity: number) => number;
  readonly lang: UiLang;
}): string | null {
  const { command } = params;
  if (command === undefined || command.kind !== "run_turn_verb") return null;
  const [patternId = "", tierText] = (command.target_id ?? "").split(":");
  const pattern = params.patterns.find((p) => p.pattern_id === patternId);
  if (pattern === undefined) return null;
  const quote = resolveTalismanDrawQuote({
    pattern,
    tier: tierText === undefined ? pattern.tier : Number(tierText),
    realmIndex: params.realmIndex,
    config: params.config,
  });
  return drawBlockReason({
    pattern,
    quote,
    crafter: params.crafter,
    materialValueLt: params.ownedDrawMaterialLt(quote.minRarity),
    lang: params.lang,
  });
}

const signedPts = (n: number): string => `${n >= 0 ? "+" : ""}${round1(n)}%`;

/** What the server's odds were computed from. Only server-sent points carry a percentage. */
export function buildDrawOddsNotes(quote: TalismanDrawQuote, crafter: TalismanCrafterStats, lang: UiLang): readonly TalismanBreakdownStep[] {
  return [
    { label: uiText(lang, "Phù Đạo level", "Cấp Phù Đạo", "符道等级"), value: `${crafter.skillLevel} / ${quote.requiredSkill}+` },
    { label: uiText(lang, "Soul", "Thần Hồn", "神魂"), value: `${crafter.soul}` },
    { label: uiText(lang, "Water purity", "Thủy căn", "水灵根"), value: `${crafter.waterPurity}` },
    ...(crafter.altarSuccessPts !== 0 ? [{ label: uiText(lang, `Talisman Altar Lv.${crafter.altarLevel}`, `Phù Án C${crafter.altarLevel}`, `符案 ${crafter.altarLevel}级`), value: signedPts(crafter.altarSuccessPts) }] : []),
    ...(crafter.hallSuccessPts !== 0 ? [{ label: uiText(lang, "Sect Talisman Hall", "Phù Đường Tông Môn", "宗门符堂"), value: signedPts(crafter.hallSuccessPts) }] : []),
    ...(quote.exact ? [] : [{ label: uiText(lang, "Lower tier", "Bậc thấp hơn", "较低品阶"), value: uiText(lang, "easier than quoted", "dễ hơn mức báo", "比报价更易") }]),
  ];
}

/** Ink cost notes: the server's own cut, and the Calligrapher refund when it applies. */
export function buildDrawInkNotes(quote: TalismanDrawQuote, crafter: TalismanCrafterStats, lang: UiLang): readonly TalismanBreakdownStep[] {
  return [
    ...(crafter.inkCutPct !== null ? [{ label: uiText(lang, "Water root and altar cut", "Giảm nhờ Thủy căn và Phù Án", "水灵根与符案减免"), value: `-${round1(crafter.inkCutPct)}%` }] : []),
    ...(quote.inkFailRefundLt > 0 ? [{ label: uiText(lang, "Calligrapher refund on failure", "Thư Pháp hoàn trả khi hỏng", "书法家失败返还"), value: `${quote.inkFailRefundLt} LT` }] : []),
    ...(quote.exact ? [] : [{ label: uiText(lang, "Lower tier", "Bậc thấp hơn", "较低品阶"), value: uiText(lang, "scaled from your top tier", "quy đổi từ bậc cao nhất", "按最高品阶折算") }]),
  ];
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
  /** Compressed art coefficient `C_pb`. This is an art strength factor, never a charge count. */
  readonly cPb: number;
  /** Upper bound when `C_pb` depends on the sealed art. */
  readonly cPbMax?: number;
  /** Charges the finished Phù Bảo holds. */
  readonly maxCharges?: number;
  readonly usesPerFight?: number;
  readonly inkFailRefundLt?: number;
  readonly mPb: number;
  readonly xpSuccess: number;
  readonly xpFail: number;
  readonly exhaustionPenaltyPct: number;
  readonly exhaustionSuccessSeasons: number;
  readonly exhaustionFailSeasons: number;
  readonly stopTriggers: readonly string[];
}

/** Finds the server quote for a 1-based seal tier (`3..=5`). */
export function findPhuBaoQuote(
  quotes: readonly PhuBaoTierQuoteDto[] | null | undefined,
  wireTier: number,
): PhuBaoTierQuoteDto | null {
  return quotes?.find((q) => q.tier + 1 === Math.trunc(wireTier)) ?? null;
}

/**
 * First reason the server would refuse to begin this seal, or `null` when it is valid.
 * Source talisman, art and materials are optional: the server picks them when left empty.
 */
export function sealBlockReason(params: {
  readonly quote: PhuBaoTierQuoteDto | null;
  readonly exhaustionSeasons: number;
  readonly sealableArtCount: number;
  readonly slotted: SlottedMaterialSummary;
  readonly slottedCount: number;
  /** Value of all owned materials the server could auto-pick for this tier. */
  readonly ownedMaterialValueLt: number;
  readonly lang: UiLang;
}): string | null {
  const { quote, slotted, lang } = params;
  if (params.exhaustionSeasons > 0) {
    return uiText(lang, `Sealing exhaustion: ${params.exhaustionSeasons} season(s) remaining.`, `Suy kiệt phong ấn: còn ${params.exhaustionSeasons} mùa.`, `封印疲惫：剩余 ${params.exhaustionSeasons} 季。`);
  }
  if (quote === null) return uiText(lang, "No sealing quote for this tier yet.", "Chưa có báo giá phong ấn cho bậc này.", "该品阶暂无封印报价。");
  const t = quote.tier + 1;
  if (!quote.realm_ok) return uiText(lang, `Your realm is too low to seal T${t}.`, `Cảnh giới chưa đủ để phong ấn T${t}.`, `境界不足，无法封印 T${t}。`);
  if (!quote.pattern_known) return uiText(lang, `Learn the T${t} Phù Bảo pattern first.`, `Cần học phù đồ Phù Bảo T${t} trước.`, `请先学会 T${t} 符宝图谱。`);
  if (!quote.skill_ok) return uiText(lang, `Needs Phù Đạo Lv.${quote.min_skill_level}.`, `Cần Phù Đạo C${quote.min_skill_level}.`, `需符道 ${quote.min_skill_level} 级。`);
  if (params.sealableArtCount === 0) return uiText(lang, "You know no combat art that can be sealed.", "Chưa có pháp thuật nào phong ấn được.", "尚无可封印的已学法术。");
  if (!quote.stones_ok) return uiText(lang, `Not enough Spirit Stones for ink (need ${formatNum(quote.ink_escrow_lt, 0)} LT).`, `Không đủ Linh Thạch mua chu sa (cần ${formatNum(quote.ink_escrow_lt, 0)} LT).`, `灵石不足以购置朱砂（需 ${formatNum(quote.ink_escrow_lt, 0)} 灵石）。`);
  if (!quote.can_seal) return uiText(lang, "Another long craft is already under way.", "Đang có công trình dài hạn khác.", "已有其他长期炼制进行中。");
  if (slotted.tooCommon > 1) return uiText(lang, `Only one picked catalyst may be below rarity ${quote.min_rarity}.`, `Chỉ được chọn một xúc tác dưới phẩm ${quote.min_rarity}.`, `低于 ${quote.min_rarity} 阶的材料只能选一份作引物。`);
  const value = params.slottedCount > 0 ? slotted.totalValueLt : params.ownedMaterialValueLt;
  if (value < quote.v_mat_req) {
    return uiText(
      lang,
      `Needs ${formatNum(quote.v_mat_req, 0)} LT of rarity ${quote.min_rarity}+ materials (you have ${formatNum(Math.floor(value), 0)} LT).`,
      `Cần ${formatNum(quote.v_mat_req, 0)} LT nguyên liệu phẩm ${quote.min_rarity}+ (hiện có ${formatNum(Math.floor(value), 0)} LT).`,
      `需 ${quote.min_rarity} 阶以上材料共 ${formatNum(quote.v_mat_req, 0)} 灵石（当前 ${formatNum(Math.floor(value), 0)}）。`,
    );
  }
  return null;
}

/** Builds before/after confirmation data for `TalismanConfirmSealModal` from the server quote. */
export function buildSealConfirmPreview(params: {
  readonly quote: PhuBaoTierQuoteDto;
  readonly artName: string;
  readonly elementName: string;
  readonly slotted: SlottedMaterialSummary;
  readonly slottedStacks: number;
  readonly crafter: TalismanCrafterStats;
  readonly lang: UiLang;
}): SealConfirmPreview {
  const { quote, crafter, lang } = params;
  const ageBefore = Math.round(crafter.ageYears * 100) / 100;
  const ageAfter = Math.round((crafter.ageYears + quote.seasons * 0.25) * 100) / 100;
  return {
    tier: quote.tier + 1,
    seasons: quote.seasons,
    artName: params.artName,
    elementName: params.elementName,
    ageBefore,
    ageAfter,
    lifespanAfter: Math.max(0, round1(crafter.lifespanMaxYears - ageAfter)),
    stonesBefore: crafter.stonesLt,
    stonesAfter: crafter.stonesLt - quote.ink_escrow_lt,
    inkLt: quote.ink_escrow_lt,
    inkFailRefundLt: quote.ink_fail_refund_lt,
    materialStacks: params.slottedStacks,
    vStruct: Math.floor(params.slotted.totalValueLt),
    vReq: quote.v_mat_req,
    successPct: quote.base_odds_pct,
    cPb: quote.c_pb_min,
    cPbMax: quote.c_pb_max,
    maxCharges: quote.max_charges,
    usesPerFight: quote.uses_per_fight,
    mPb: quote.base_m_pb,
    xpSuccess: quote.xp_success,
    xpFail: quote.xp_fail,
    exhaustionPenaltyPct: quote.exhaustion_cult_penalty_pct,
    exhaustionSuccessSeasons: quote.exhaustion_success_seasons,
    exhaustionFailSeasons: quote.exhaustion_fail_seasons,
    stopTriggers: [
      uiText(lang, "Life-threatening combat ambush or duel challenge.", "Bị phục kích sinh tử hoặc khiêu chiến.", "遭遇生死截杀或决斗挑战。"),
      uiText(lang, "Fatal injury, severe pill toxicity, or Heart-Demon spike.", "Trọng thương, đan độc bùng phát hoặc Tâm Ma tăng vọt.", "重伤、丹毒爆发或心魔骤升。"),
      uiText(lang, "Abode eviction or unpaid upkeep confiscation.", "Mất động phủ do nợ phí duy trì.", "洞府欠费被收回。"),
      uiText(lang, "Sect expulsion, summons, or mandatory war decree.", "Tông môn triệu tập hoặc biến cố lớn.", "宗门急召、逐出或战事命令。"),
      uiText(lang, "Lifespan drops below 1 year remaining.", "Thọ nguyên còn dưới 1 năm.", "寿元不足一年。"),
      uiText(lang, "Manual Cancel Sealing action from the Talisman Desk.", "Người chơi chủ động hủy phong ấn.", "玩家主动取消封印。"),
      uiText(lang, "World calamity milestone requiring immediate decision.", "Đại kiếp thiên hạ cần quyết sách ngay.", "天下大劫需即刻决断。"),
    ],
  };
}

const SEAL_MATERIAL_KINDS: ReadonlySet<string> = new Set(["material", "ore", "beast_material", "special", "beast_core"]);

/**
 * Sums hand-picked seal units. A herb, or one material below the rarity floor, can only serve as
 * the elemental catalyst, so it is counted in `tooCommon` and adds no structural value.
 */
export function summarizeSealMaterials(
  units: readonly ItemCardDto[],
  minRarity: number,
  rarityByTemplate?: ReadonlyMap<string, number>,
): SlottedMaterialSummary {
  const isHerb = (it: ItemCardDto): boolean => it.kind.trim().toLowerCase() === "herb";
  const structural = summarizeSlottedMaterials(units.filter((it) => !isHerb(it)), minRarity, rarityByTemplate);
  return { ...structural, tooCommon: structural.tooCommon + units.filter(isHerb).length };
}

/** Total value of owned materials the server may auto-pick for a seal at `minRarity`. */
export function sumSealMaterialsLt(
  items: readonly ItemCardDto[],
  minRarity: number,
  rarityByTemplate?: ReadonlyMap<string, number>,
): number {
  let total = 0;
  for (const it of items) {
    if (it.bound || it.reserved || it.consigned || it.lost || (it.template_id ?? "") === "linh_thach_khoang") continue;
    if (!SEAL_MATERIAL_KINDS.has(it.kind.trim().toLowerCase()) || resolveMaterialRarity(it, rarityByTemplate) < minRarity) continue;
    total += Math.max(0, finite(it.value_lt)) * Math.max(0, Math.floor(finite(it.qty)));
  }
  return total;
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
