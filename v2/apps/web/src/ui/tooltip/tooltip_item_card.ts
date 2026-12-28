/**
 * Global Item Hover Card registry & `TooltipView` payload adapter (`ADR-0005`).
 *
 * Allows Inventory, Market, Auction, Barter, Character, and `ItemCardView` to pass
 * full `ItemCardDto` + equipped comparison into `TooltipLayer` hover cards seamlessly,
 * while also synthesizing rich BG3 item cards for resolved `item:*` tooltip links.
 */

import type { ItemCardDto, SetBonusDto, TooltipView } from "@ttd/bridge-types";
import { lookupItemCatalogEnrichment } from "../components/item_card_catalog.js";
import {
  buildItemCardModel,
  formatCardKindLabel,
  formatItemRarity,
  type ItemNatalInfo,
} from "../components/item_card_model.js";
import { humanizeSlug, uiText, type UiLang } from "../components/panel_styles.js";

export interface TooltipItemCardPayload {
  readonly item: ItemCardDto;
  readonly equippedComparison?: ItemCardDto | null;
  readonly setBonuses?: readonly SetBonusDto[];
  readonly wornItems?: readonly ItemCardDto[];
  readonly natalInfo?: ItemNatalInfo | null;
  readonly isSlottedTalisman?: boolean;
  readonly reservedSealing?: boolean;
  readonly lang?: UiLang;
}

export type ItemCardTooltipView = TooltipView & {
  readonly item_card?: TooltipItemCardPayload;
};

const MAX_REGISTRY_ENTRIES = 512;
const itemCardRegistry = new Map<string, TooltipItemCardPayload>();
let trackedWorldResetEpoch: number | null = null;

function normRegKey(key: string): string {
  return key.trim().toLowerCase();
}

/**
 * Synchronizes the global tooltip item registry against the active `worldResetEpoch`,
 * clearing all stale previous-world entries on world/session reset.
 */
export function syncTooltipItemCardEpoch(worldResetEpoch: number): void {
  if (trackedWorldResetEpoch !== null && trackedWorldResetEpoch !== worldResetEpoch) {
    itemCardRegistry.clear();
  }
  trackedWorldResetEpoch = worldResetEpoch;
}

function setBoundedEntry(key: string, payload: TooltipItemCardPayload): void {
  const k = normRegKey(key);
  if (k.length === 0) return;
  if (itemCardRegistry.has(k)) {
    itemCardRegistry.delete(k);
  } else if (itemCardRegistry.size >= MAX_REGISTRY_ENTRIES) {
    const oldest = itemCardRegistry.keys().next();
    if (!oldest.done) itemCardRegistry.delete(oldest.value);
  }
  itemCardRegistry.set(k, payload);
}

/** Registers a rich item card + optional equipped comparison for global `TooltipLayer` hover resolution. */
export function registerTooltipItemCard(payload: TooltipItemCardPayload, extraKey?: string): void {
  const { item } = payload;
  setBoundedEntry(`item:${item.id}`, payload);
  const tpl = (item.template_id ?? "").trim();
  if (tpl.length > 0) {
    const tplKey = normRegKey(`item:${tpl}`);
    const existing = itemCardRegistry.get(tplKey);
    // Preserve template-level lookup without overwriting across different item instances.
    if (existing === undefined || existing.item.id === item.id) {
      setBoundedEntry(tplKey, payload);
    }
  }
  if (extraKey !== undefined && extraKey.trim().length > 0) {
    const normalizedExtra = normRegKey(extraKey);
    if (tpl.length === 0 || normalizedExtra !== normRegKey(`item:${tpl}`)) {
      setBoundedEntry(normalizedExtra, payload);
    }
  }
}

/** Batch-registers a list of items (e.g., from Inventory, Market, Auction, Barter, or Character). */
export function registerTooltipItemCards(
  items: readonly ItemCardDto[],
  resolvePayload?: (item: ItemCardDto) => Omit<TooltipItemCardPayload, "item">,
): void {
  for (const item of items) {
    const extra = resolvePayload !== undefined ? resolvePayload(item) : {};
    registerTooltipItemCard({ item, ...extra });
  }
}

/** Clears the global item hover card registry (for isolated unit tests or world reset). */
export function clearTooltipItemCardRegistry(): void {
  itemCardRegistry.clear();
  trackedWorldResetEpoch = null;
}

/** Builds a rich `ItemCardTooltipView` carrying the structured `item_card` payload and registers it globally. */
function describeFallbackItemEffect(item: ItemCardDto, lang: UiLang): string | null {
  const tpl = (item.template_id ?? item.id).toLowerCase();
  const nameLow = item.name.toLowerCase();
  const kind = item.kind.toLowerCase();
  if (
    tpl.includes("pha_canh") ||
    nameLow.includes("phá cảnh phù") ||
    nameLow.includes("pha canh phu") ||
    ((kind === "talisman" || kind === "phu_bao") && (item.is_bt === true || tpl.includes("breakthrough")))
  ) {
    return uiText(lang, "Breakthrough talisman · Boosts breakthrough success when used", "Phù đột phá · Tăng tỷ lệ đột phá thành công khi sử dụng", "破境符箓 · 使用时提升突破成功率");
  }
  if (kind === "manual" || kind === "cong_phap") {
    return uiText(lang, "Cultivation manual · Equip in Công Pháp slot to boost Tu Vi gain", "Công pháp tu luyện · Khảm vào ô Công Pháp để tăng tốc độ Tu Vi", "修炼功法 · 装备至功法槽位以提升修为增益");
  }
  return null;
}

export function buildItemCardTooltip(
  item: ItemCardDto,
  lang: UiLang = "en",
  options: Omit<TooltipItemCardPayload, "item" | "lang"> = {},
): ItemCardTooltipView {
  const payload: TooltipItemCardPayload = { item, lang, ...options };
  const tplKey = (item.template_id ?? "").trim();
  const key = `item:${item.id}`;
  registerTooltipItemCard(payload);

  const model = buildItemCardModel(item, lang, {
    ...(options.equippedComparison !== undefined ? { equippedComparison: options.equippedComparison } : {}),
    ...(options.setBonuses !== undefined ? { setBonuses: options.setBonuses } : {}),
    ...(options.wornItems !== undefined ? { wornItems: options.wornItems } : {}),
    ...(options.natalInfo !== undefined ? { natalInfo: options.natalInfo } : {}),
    ...(options.isSlottedTalisman !== undefined ? { isSlottedTalisman: options.isSlottedTalisman } : {}),
    ...(options.reservedSealing !== undefined ? { reservedSealing: options.reservedSealing } : {}),
  });
  const statLines =
    item.stat_labels.length > 0
      ? item.stat_labels.join(" · ")
      : model.modifiers.length > 0
        ? model.modifiers.map((m) => m.text).join(" · ")
        : describeFallbackItemEffect(item, lang) ?? uiText(lang, "No bonus lines", "Không có dòng chỉ số", "无附加词条");
  const setTag =
    item.set_id !== null
      ? ` · ${uiText(lang, "Set", "Bộ", "套装")}: [[${item.set_id}|${humanizeSlug(item.set_id)}]]`
      : "";
  return {
    key,
    title: item.name,
    subtitle: `${formatItemRarity(item.rarity, lang)} · ${formatCardKindLabel(item.kind, lang)} · G${item.grade}`,
    body_markup: `${statLines}${setTag}`,
    breakdown: null,
    wiki_slug: `item/${tplKey.length > 0 ? tplKey : item.id}`,
    item_card: payload,
  };
}

function parseRarityFromSubtitle(sub: string): number {
  const numMatch = /\b(?:rarity|hiếm|稀有度)\s*(\d+)\b/i.exec(sub);
  if (numMatch !== null) {
    const n = Number.parseInt(numMatch[1] ?? "0", 10);
    if (Number.isFinite(n)) return Math.max(0, Math.min(6, n));
  }
  const s = sub.toLowerCase();
  if (s.includes("mythic") || s.includes("thánh") || s.includes("圣")) return 6;
  if (s.includes("immortal") || s.includes("tiên") || s.includes("仙")) return 5;
  if (s.includes("heaven") || s.includes("thiên") || s.includes("天")) return 4;
  if (s.includes("earth") || s.includes("địa") || s.includes("地")) return 3;
  if (s.includes("mystic") || s.includes("huyền") || s.includes("玄")) return 2;
  if (s.includes("spirit") || s.includes("linh") || s.includes("灵")) return 1;
  return 0;
}

function parseGradeFromSubtitle(sub: string): number {
  const m = /\b(?:g|grade\s*|bậc\s*)(\d+)\b/i.exec(sub);
  return m !== null ? Number.parseInt(m[1] ?? "0", 10) : 0;
}

/** Synthesizes a minimal BG3 `ItemCardDto` when `TooltipLayer` receives a resolved `item:*` `TooltipView` not in registry. */
export function synthesizeItemCardFromTooltipView(
  view: TooltipView,
  lang: UiLang = "en",
): TooltipItemCardPayload | null {
  const keyLow = normRegKey(view.key);
  if (!keyLow.startsWith("item:")) return null;
  const rawSlug = view.key.slice(5).trim();
  if (rawSlug.length === 0) return null;
  const sub = view.subtitle ?? "";
  const statLabels = view.body_markup
    .split(/\s*[·\n]\s*/)
    .map((s) => s.replace(/\[\[[^|\]]+\|([^\]]+)\]\]/g, "$1").trim())
    .filter((s) => s.length > 0 && !/^set:/i.test(s) && !/^no bonus lines$/i.test(s));

  const stubItem: ItemCardDto = {
    id: rawSlug,
    name: view.title.trim() || humanizeSlug(rawSlug),
    kind: sub.toLowerCase().includes("pill") || sub.toLowerCase().includes("đan")
      ? "pill"
      : sub.toLowerCase().includes("manual") || sub.toLowerCase().includes("công pháp")
        ? "cong_phap"
        : sub.toLowerCase().includes("talisman") || sub.toLowerCase().includes("phù")
          ? "talisman"
          : "artifact",
    template_id: rawSlug,
    element: null,
    grade: parseGradeFromSubtitle(sub),
    rarity: parseRarityFromSubtitle(sub),
    qty: 1,
    value_lt: 0,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: statLabels,
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: sub.toLowerCase().includes("phù bảo") || sub.toLowerCase().includes("phu bao"),
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: null,
    is_combat_pill: false,
  };
  const lookup = lookupItemCatalogEnrichment(stubItem, lang);
  const enriched: ItemCardDto = {
    ...stubItem,
    ...(lookup.named?.grade !== undefined && stubItem.grade === 0 ? { grade: lookup.named.grade } : {}),
    ...(lookup.named?.element ? { element: lookup.named.element } : {}),
    ...(lookup.set !== null ? { set_id: lookup.set.id } : {}),
  };
  return { item: enriched, lang };
}

/**
 * Resolves a `TooltipItemCardPayload` ONLY from an explicit `view.item_card` or a
 * caller-registered entry in the item card registry (never hijacks plain-text tooltips
 * on `item:*` keys with synthesized cards; mirrors v1 `tooltip_layer.gd:364-370`).
 */
export function resolveTooltipItemCard(
  view: TooltipView,
  _lang: UiLang = "en",
): TooltipItemCardPayload | null {
  const extended = view as ItemCardTooltipView;
  if (extended.item_card !== undefined) {
    return extended.item_card;
  }
  const byKey = itemCardRegistry.get(normRegKey(view.key));
  if (byKey !== undefined) {
    return byKey;
  }
  return null;
}
