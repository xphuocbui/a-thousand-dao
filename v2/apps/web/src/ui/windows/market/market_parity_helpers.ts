/**
 * Pure Market v1 parity helpers: disruption banners, Claim Box headroom & fitting,
 * in-place Consign NPC-cap warnings, equipped item comparisons, and rich tooltip /
 * `Ctrl+C` breakdown formatters.
 *
 * Uses CSS custom properties from `rosewood.css` with strict type safety.
 */

import type { ItemCardDto, MarketPriceDto, MarketShowcaseLotDto, MarketView, TooltipView } from "@ttd/bridge-types";
import { humanizeSlug, rarityLabel, type UiLang } from "../../components/panel_styles.js";
import { ESCROW_FEE_RATE } from "../auction/auction_logic.js";
import {
  computeRetailMarkupBreakdown,
  formatMarketStones,
  normalizeMarketNumber,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketListing,
  type MarketStoneFormat,
} from "./market_helpers.js";

/** Structured server-supplied price breakdown step (`Breakdown.to_dict().steps`). */
export interface MarketBreakdownStepDto {
  readonly label: string;
  readonly op?: string | null;
  readonly value: number;
  readonly after?: number | null;
}

/** Per-item entry inside a settlement Claim Box when emitted by Rust. */
export interface MarketClaimBoxItemDto {
  readonly id?: string;
  readonly item_id?: string;
  readonly name: string;
  readonly kind?: string | null;
  readonly rarity?: number | null;
  readonly qty?: number | null;
  readonly weight_unit?: number | null;
  readonly text?: string | null;
  readonly lore?: string | null;
  readonly auction_id?: string | null;
  readonly template_id?: string | null;
  readonly element?: string | null;
}

/** Optional war-severed trade link payload emitted on `MarketView`. */
export interface WarSeveredLinkDto {
  readonly other_region_name?: string | null;
  readonly other_market_id?: string | null;
}

/** Extended `MarketView` accepting optional v1 parity fields alongside Rust wire fields. */
export type ExtendedMarketView = Omit<MarketView, "chronic_shortage" | "war_severed_links" | "claim_box_items"> & {
  readonly chronic_shortage?: boolean | readonly string[] | null;
  readonly chronic_shortages?: readonly string[] | null;
  readonly class_details?: Readonly<Record<string, { readonly chronic_shortage?: boolean | null }>> | null;
  readonly war_severed_links?: readonly (string | WarSeveredLinkDto)[] | number | null;
  readonly war_severed_count?: number | null;
  readonly claim_box_items?: readonly MarketClaimBoxItemDto[] | null;
  readonly consign_count?: number | null;
  readonly consign_max_lots?: number | null;
};

/** Extended `MarketPriceDto` accepting optional breakdown/disruption/lore fields. */
export type ExtendedMarketPriceDto = MarketPriceDto & {
  readonly chronic_shortage?: boolean | null;
  readonly breakdown_steps?: readonly MarketBreakdownStepDto[] | null;
  readonly lore?: string | null;
  readonly elixir_cap_note?: string | null;
};

/** Extended `MarketShowcaseLotDto` accepting optional rich ItemCard/breakdown/disruption fields. */
export type ExtendedMarketShowcaseLotDto = MarketShowcaseLotDto & {
  readonly rarity?: number | null;
  readonly element?: string | null;
  readonly root_match?: boolean | null;
  readonly affixes?: readonly string[] | null;
  readonly granted_arts?: readonly string[] | null;
  readonly stat_labels?: readonly string[] | null;
  readonly set_id?: string | null;
  readonly lore?: string | null;
  readonly elixir_cap_note?: string | null;
  readonly breakdown_steps?: readonly MarketBreakdownStepDto[] | null;
  readonly chronic_shortage?: boolean | null;
  readonly equipped_compare?: EquippedComparisonResult | null;
};

/** Resolved disruption summary for `ChronicShortageBanner` and `WarSeveredLinksBanner`. */
export interface MarketDisruptionSummary {
  readonly hasChronic: boolean;
  readonly chronicClasses: readonly string[];
  readonly chronicClassSet: ReadonlySet<string>;
  readonly warSeveredCount: number;
  readonly warSeveredPartners: readonly string[];
}

/** Equipped item comparison summary rendered in detail dossiers & hover tooltips. */
export interface EquippedComparisonResult {
  readonly equippedName: string;
  readonly equippedSlot: string;
  readonly equippedGrade: number;
  readonly equippedRarity: number;
  readonly equippedValueLt: number;
  readonly gradeDelta: number;
  readonly rarityDelta: number;
  readonly valueDeltaLt: number;
  readonly deltaPowerPct: number | null;
}

/** Resolves market disruptions (`ChronicShortageBanner`, `WarSeveredLinksBanner`) from `MarketView`. */
export function resolveMarketDisruptions(view: ExtendedMarketView | null): MarketDisruptionSummary {
  const chronicSet = new Set<string>();
  const chronicClasses: string[] = [];
  let hasChronic = false;
  const partners: string[] = [];
  let warCount = 0;

  if (view === null) {
    return { hasChronic: false, chronicClasses: [], chronicClassSet: chronicSet, warSeveredCount: 0, warSeveredPartners: [] };
  }

  const addChronic = (raw: string): void => {
    const clean = raw.trim().toLowerCase();
    if (clean.length > 0 && !chronicSet.has(clean)) {
      chronicSet.add(clean);
      chronicClasses.push(clean);
      hasChronic = true;
    }
  };

  if (view.chronic_shortage === true) hasChronic = true;
  else if (Array.isArray(view.chronic_shortage)) { for (const c of view.chronic_shortage) addChronic(String(c)); }
  for (const c of view.chronic_shortages ?? []) addChronic(String(c));
  if (view.class_details !== null && view.class_details !== undefined) {
    for (const [cid, det] of Object.entries(view.class_details)) {
      if (det?.chronic_shortage === true) addChronic(cid);
    }
  }
  for (const p of view.prices as readonly ExtendedMarketPriceDto[]) {
    if (p.chronic_shortage === true) addChronic(p.good_id);
  }
  for (const l of view.showcase_lots as readonly ExtendedMarketShowcaseLotDto[]) {
    if (l.chronic_shortage === true) addChronic(l.item_id);
  }

  const rawWar = view.war_severed_links;
  if (Array.isArray(rawWar)) {
    warCount = Math.max(warCount, rawWar.length);
    for (const entry of rawWar) {
      if (typeof entry === "string") {
        const s = entry.trim();
        if (s.length > 0 && !partners.includes(s)) partners.push(s);
      } else if (entry !== null && typeof entry === "object") {
        const label = (entry.other_region_name ?? entry.other_market_id ?? "").trim();
        if (label.length > 0 && !partners.includes(label)) partners.push(label);
      }
    }
  } else if (typeof rawWar === "number" && Number.isFinite(rawWar)) {
    warCount = Math.max(warCount, Math.trunc(rawWar));
  }
  if (typeof view.war_severed_count === "number" && Number.isFinite(view.war_severed_count)) {
    warCount = Math.max(warCount, Math.trunc(view.war_severed_count));
  }

  return {
    hasChronic,
    chronicClasses,
    chronicClassSet: chronicSet,
    warSeveredCount: Math.max(0, warCount),
    warSeveredPartners: partners,
  };
}

/** True when a specific listing belongs to a chronic-shortage class or carries `chronicShortage`. */
export function isListingChronicShortage(
  disruptions: MarketDisruptionSummary,
  listing: Pick<MarketListing, "goodId" | "classId" | "itemId"> & { readonly chronicShortage?: boolean },
): boolean {
  if (listing.chronicShortage === true) return true;
  const keys = [listing.classId, listing.goodId, listing.itemId]
    .filter((k): k is string => typeof k === "string" && k.trim().length > 0)
    .map((k) => k.trim().toLowerCase());
  return keys.some((k) => disruptions.chronicClassSet.has(k));
}

/** Computes Claim Box cargo headroom and greedy fitting item IDs matching `market_window.gd:1456-1474`. */
export function computeClaimBoxFitting(
  items: readonly MarketClaimBoxItemDto[],
  carryWeight: number,
  cargoCap: number,
): {
  readonly freeWt: number;
  readonly fittingIds: readonly string[];
  readonly totalWeight: number;
} {
  const safeCap = Math.max(1, Math.trunc(cargoCap));
  const safeCarry = Math.max(0, Math.trunc(carryWeight));
  const freeWt = Math.max(0, safeCap - safeCarry);
  let remWt = freeWt;
  let totalWeight = 0;
  const fittingIds: string[] = [];
  for (const it of items) {
    const unitWt = Math.max(0, Math.trunc(it.weight_unit ?? 1));
    const qty = Math.max(1, Math.trunc(it.qty ?? 1));
    const wt = unitWt * qty;
    totalWeight += wt;
    if (wt <= remWt) {
      const cid = it.id ?? it.item_id ?? "";
      if (cid.length > 0) fittingIds.push(cid);
      remWt -= wt;
    }
  }
  return { freeWt, fittingIds, totalWeight };
}

/**
 * Computes NPC bidding-cap ratio and LT ceiling for Consign Lot warnings (`market_window.gd:3448-3460`).
 * High-rarity / unique artifacts command a `1.85×` NPC cap; standard Tier-2 lots cap at `1.65×`.
 */
export function computeConsignNpcCap(
  item: Pick<ExtendedMarketItemDto, "rarity" | "value_lt" | "appraised_lt" | "set_id" | "is_natal"> & {
    readonly npc_cap_ratio?: number | null;
  },
): {
  readonly appraisedLt: number;
  readonly depositLt: number;
  readonly minReserveLt: number;
  readonly maxReserveLt: number;
  readonly defaultReserveLt: number;
  readonly capRatio: number;
  readonly npcCapLt: number;
} {
  const appraisedRaw =
    typeof item.appraised_lt === "number" && Number.isFinite(item.appraised_lt) && item.appraised_lt > 0
      ? item.appraised_lt
      : item.value_lt;
  const appraisedLt = Math.max(1, Math.floor(Number.isFinite(appraisedRaw) ? appraisedRaw : 1));
  const depositLt = Math.max(1, Math.floor(appraisedLt * ESCROW_FEE_RATE));
  const maxReserveLt = Math.max(depositLt, Math.floor(appraisedLt * 10));
  const defaultReserveLt = Math.max(depositLt, Math.min(maxReserveLt, Math.round(appraisedLt * 0.85)));
  const itemExt = item as typeof item & {
    readonly shelf_origin?: boolean;
    readonly market_bought?: boolean;
    readonly max_uses?: number | null;
  };
  const capRatio =
    typeof item.npc_cap_ratio === "number" && Number.isFinite(item.npc_cap_ratio) && item.npc_cap_ratio > 0
      ? item.npc_cap_ratio
      : itemExt.shelf_origin === true || itemExt.market_bought === true
        ? 0.55
        : typeof itemExt.max_uses === "number" && itemExt.max_uses > 0
          ? 0.79
          : 1.35;
  const npcCapLt = Math.max(depositLt, Math.floor(appraisedLt * capRatio));
  return {
    appraisedLt,
    depositLt,
    minReserveLt: depositLt,
    maxReserveLt,
    defaultReserveLt,
    capRatio,
    npcCapLt,
  };
}

/** Returns true when a consignable item triggers a forbidden-legacy `-40` standing warning. */
export function isConsignForbiddenLegacy(
  item: {
    readonly id?: string;
    readonly sect_owner_id?: string | null;
    readonly contraband_tag?: string | null;
    readonly contraband_tags?: readonly string[];
    readonly is_forbidden_outside?: boolean | null;
  },
): boolean {
  if (item.is_forbidden_outside === true) return true;
  if (typeof item.sect_owner_id === "string" && item.sect_owner_id.trim().length > 0) return true;
  if (typeof item.contraband_tag === "string" && item.contraband_tag.trim().length > 0) return true;
  return Array.isArray(item.contraband_tags) && item.contraband_tags.length > 0;
}

/**
 * Normalizes an `ExtendedMarketItemDto` (optional booleans) into a strict `ItemCardDto`
 * satisfying `exactOptionalPropertyTypes: true` with zero unsafe casts.
 */
export function normalizeMarketItemCardDto(
  item: ExtendedMarketItemDto,
  extraStatLabels: readonly string[] = [],
): ItemCardDto {
  return {
    id: item.id,
    name: item.name,
    kind: item.kind,
    template_id: item.template_id,
    element: item.element,
    grade: item.grade,
    rarity: item.rarity,
    qty: item.qty,
    value_lt: item.value_lt,
    equipped: item.equipped,
    equipped_slot: item.equipped_slot,
    bound: item.bound,
    controlled: item.controlled,
    overflow: item.overflow,
    set_id: item.set_id,
    stat_labels: [...item.stat_labels, ...extraStatLabels],
    reserved: item.reserved ?? false,
    consigned: item.consigned ?? false,
    is_natal: item.is_natal ?? false,
    is_phu_bao: item.is_phu_bao ?? false,
    is_non_fungible: item.is_non_fungible ?? false,
    fence_eligible: item.fence_eligible ?? false,
    consign_eligible: item.consign_eligible ?? false,
    lost: item.lost ?? false,
    planted: item.planted ?? false,
    is_bt: item.is_bt ?? false,
    is_combat_pill: item.is_combat_pill ?? false,
  };
}

/**
 * Builds a forward-compatible `collect_claim_box` command carrying `item_ids` when non-empty
 * without unsafe casts.
 */
export function buildCollectClaimBoxCommand(
  auctionId: string | null,
  itemIds: readonly string[],
): { readonly kind: "collect_claim_box"; readonly auction_id: string | null; readonly item_ids?: string[] } {
  return itemIds.length > 0
    ? { kind: "collect_claim_box", auction_id: auctionId, item_ids: [...itemIds] }
    : { kind: "collect_claim_box", auction_id: auctionId };
}

/** Matches a target artifact/gear item against the player's currently equipped item in the same slot/kind. */
export function computeEquippedComparison(
  target: Pick<ItemCardDto, "id" | "kind" | "grade" | "rarity" | "value_lt" | "appraised_lt">,
  equippedItems: readonly ExtendedMarketItemDto[],
): EquippedComparisonResult | null {
  const tk = target.kind.trim().toLowerCase();
  const isEquipKind =
    tk.includes("artifact") ||
    tk.includes("weapon") ||
    tk.includes("armor") ||
    tk.includes("robe") ||
    tk.includes("accessory") ||
    tk.includes("relic") ||
    tk.includes("gear") ||
    tk.includes("talisman") ||
    tk.includes("phu_bao");
  if (!isEquipKind) return null;

  const equipped = equippedItems.filter((it) => it.equipped && it.id !== target.id);
  if (equipped.length === 0) return null;
  const matched =
    equipped.find((it) => it.kind.trim().toLowerCase() === tk) ??
    equipped.find((it) => {
      const slot = (it.equipped_slot ?? "").toLowerCase();
      if (tk.includes("weapon") && slot.includes("weapon")) return true;
      if ((tk.includes("armor") || tk.includes("robe")) && (slot.includes("armor") || slot.includes("robe"))) return true;
      if (tk.includes("talisman") && slot.includes("talisman")) return true;
      return tk.includes("artifact") && (slot.includes("weapon") || slot.includes("artifact") || slot.includes("relic"));
    }) ??
    equipped[0];
  if (matched === undefined) return null;

  const targetVal = target.appraised_lt && target.appraised_lt > 0 ? target.appraised_lt : target.value_lt;
  const eqVal = matched.appraised_lt && matched.appraised_lt > 0 ? matched.appraised_lt : matched.value_lt;
  const gradeDelta = target.grade - matched.grade;
  const rarityDelta = target.rarity - matched.rarity;
  const valueDeltaLt = Math.round(targetVal - eqVal);
  const deltaPowerPct = eqVal > 0 ? Math.round(((targetVal - eqVal) / eqVal) * 1000) / 10 : null;
  return {
    equippedName: matched.name,
    equippedSlot: matched.equipped_slot ?? matched.kind,
    equippedGrade: matched.grade,
    equippedRarity: matched.rarity,
    equippedValueLt: Math.round(eqVal),
    gradeDelta,
    rarityDelta,
    valueDeltaLt,
    deltaPowerPct,
  };
}

/** Builds structured breakdown lines (server-supplied `breakdown_steps` preferred, Formula G fallback). */
export function resolveListingBreakdownSteps(
  listing: MarketListing & { readonly breakdownSteps?: readonly MarketBreakdownStepDto[] | null },
  placeKind: string | null,
  lang: UiLang,
): readonly MarketBreakdownStepDto[] {
  if (Array.isArray(listing.breakdownSteps) && listing.breakdownSteps.length > 0) {
    return listing.breakdownSteps;
  }
  const bd = computeRetailMarkupBreakdown(listing, placeKind);
  const steps: MarketBreakdownStepDto[] = [
    {
      label: trMarket(lang, "Base value", "Giá gốc", "基础价值"),
      op: "=",
      value: normalizeMarketNumber(bd.baseValueLt, 1),
      after: normalizeMarketNumber(bd.baseValueLt, 1),
    },
    {
      label: trMarket(lang, "Market index", "Hệ số thị trường", "市场指数"),
      op: "×",
      value: Number(bd.marketIndex.toFixed(2)),
      after: normalizeMarketNumber(bd.baseValueLt * bd.marketIndex, 1),
    },
    {
      label: trMarket(
        lang,
        `Retail spread (${bd.isCrafted ? "crafted" : "bulk"})`,
        `Chênh lệch bán lẻ (${bd.isCrafted ? "thành phẩm" : "nguyên liệu"})`,
        `零售加价 (${bd.isCrafted ? "成品" : "大宗"})`,
      ),
      op: "×",
      value: Number(bd.retailSpread.toFixed(2)),
      after: normalizeMarketNumber(bd.baseValueLt * bd.marketIndex * bd.retailSpread, 1),
    },
    {
      label: trMarket(lang, "Settlement margin", "Biên độ địa điểm", "城镇溢价"),
      op: "×",
      value: Number(bd.settlementMargin.toFixed(2)),
      after: normalizeMarketNumber(bd.expectedUnitLt, 1),
    },
  ];
  if (bd.hasActorModifier) {
    steps.push({
      label: trMarket(lang, "Presence / Standing", "Mị lực / Uy tín", "魅力 / 声望"),
      op: "×",
      value: Number(bd.residualMult.toFixed(2)),
      after: bd.actualUnitLt,
    });
  }
  return steps;
}

/** Formats breakdown lines into plain text for `Ctrl+C` clipboard copy. */
export function formatMarketBreakdownCopyText(
  title: string,
  steps: readonly MarketBreakdownStepDto[],
  unitCostLabel: string,
  marketLabel: string,
): string {
  const lines = [
    `${title} — ${unitCostLabel} (${marketLabel})`,
    ...steps.map((s) => {
      const op = s.op ?? "·";
      const afterTxt = typeof s.after === "number" ? ` -> ${s.after}` : "";
      return `  ${s.label}: ${op} ${s.value}${afterTxt}`;
    }),
  ];
  return lines.join("\n");
}

/** Builds a rich v1-style hover tooltip (`item_card`, equipped comparison, breakdown, lore, warnings). */
export function buildRichMarketRowTooltip(params: {
  readonly key: string;
  readonly name: string;
  readonly subtitle: string;
  readonly rarity: number;
  readonly stockText: string;
  readonly unitCost: number;
  readonly stoneFormat: MarketStoneFormat;
  readonly element?: string | null;
  readonly rootMatch?: boolean | null;
  readonly statLabels?: readonly string[];
  readonly affixes?: readonly string[];
  readonly grantedArts?: readonly string[];
  readonly comparison?: EquippedComparisonResult | null;
  readonly breakdownSteps?: readonly MarketBreakdownStepDto[];
  readonly lore?: string | null;
  readonly isManual?: boolean;
  readonly elixirCapNote?: string | null;
  readonly isChronicShortage?: boolean;
  readonly lang: UiLang;
}): TooltipView {
  const { lang } = params;
  const parts: string[] = [
    `${params.subtitle} · ${params.stockText} · ${formatMarketStones(params.unitCost, params.stoneFormat, lang)} LT`,
  ];
  if (params.element) {
    const matchTag =
      params.rootMatch === true
        ? ` (${trMarket(lang, "Root Match", "Hợp Linh Căn", "契合灵根")})`
        : "";
    parts.push(`${trMarket(lang, "Element", "Ngũ hành", "五行")}: ${humanizeSlug(params.element)}${matchTag}`);
  }
  if (params.statLabels && params.statLabels.length > 0) {
    parts.push(params.statLabels.join(" · "));
  }
  if (params.affixes && params.affixes.length > 0) {
    parts.push(`${trMarket(lang, "Affixes", "Thuộc tính", "词条")}: ${params.affixes.join(", ")}`);
  }
  if (params.grantedArts && params.grantedArts.length > 0) {
    parts.push(`${trMarket(lang, "Granted Arts", "Chiêu thức kèm", "附带神通")}: ${params.grantedArts.join(", ")}`);
  }
  if (params.comparison) {
    const c = params.comparison;
    const sign = c.valueDeltaLt >= 0 ? "+" : "";
    const pwr = c.deltaPowerPct !== null ? ` (${c.deltaPowerPct >= 0 ? "+" : ""}${c.deltaPowerPct}%)` : "";
    parts.push(
      `${trMarket(lang, "vs Equipped", "So đang dùng", "对比已装备")} ${c.equippedName}: ${sign}${c.valueDeltaLt} LT${pwr}`,
    );
  }
  if (params.isChronicShortage) {
    parts.push(trMarket(lang, "Chronic shortage — elevated local price.", "Thiếu hụt kéo dài — giá địa phương tăng cao.", "长期紧缺——本地价格偏高。"));
  }
  if (params.isManual) {
    parts.push(trMarket(lang, "Market-bought manual (max 0.55× resale).", "Công pháp mua tại chợ (bán lại tối đa 0.55×).", "坊市购得功法（转售最高0.55×）。"));
  }
  if (params.elixirCapNote) {
    parts.push(params.elixirCapNote);
  }
  if (params.lore) {
    parts.push(params.lore);
  }

  return {
    key: params.key,
    title: params.name,
    subtitle: `${rarityLabel(params.rarity, lang)} · ${params.subtitle}`,
    body_markup: parts.join("\n"),
    breakdown:
      params.breakdownSteps && params.breakdownSteps.length > 0
        ? {
            label_key: trMarket(lang, "Price Breakdown", "Chi tiết giá", "价格明细"),
            total: params.unitCost,
            steps: params.breakdownSteps.map((s) => ({
              label_key: s.label,
              value: s.value,
              op:
                s.op === "="
                  ? { kind: "set" as const }
                  : s.op === "+"
                    ? { kind: "add" as const }
                    : { kind: "mul" as const },
              ...(s.after !== undefined ? { after: s.after } : {}),
            })),
          }
        : null,
    wiki_slug: null,
  };
}
