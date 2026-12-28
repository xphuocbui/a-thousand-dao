/**
 * Pure TypeScript BG3 Item Card data model (`src/ui/windows/item_card_view.gd`).
 *
 * Builds `RichItemCardModel` from live `ItemCardDto` + optional catalog enrichment
 * while re-exporting combat comparison & formatting helpers from `item_card_compare.ts`.
 */

import type { ItemCardDto, SetBonusDto } from "@ttd/bridge-types";
import { formatNum, humanizeSlug, uiText, type UiLang } from "./panel_styles.js";
import {
  getCachedItemCatalog,
  lookupItemCatalogEnrichment,
  type CatalogModifierRaw,
  type ItemCatalogBundle,
} from "./item_card_catalog.js";
import {
  buildPhuBaoInfo,
  computeItemCombatComparison,
  estimateItemWeight,
  formatCardKindLabel,
  formatItemCopyTextFromModel,
  formatItemRarity,
  formatNatalTenure,
  inferStatSymbolId,
  parseCombatStatsFromItem,
  resolveRarityWoodBorder,
  resolveTalismanRoleBadge,
  type ParsedCombatStats,
} from "./item_card_compare.js";

export {
  buildPhuBaoInfo,
  computeItemCombatComparison,
  estimateItemWeight,
  formatCardKindLabel,
  formatItemRarity,
  formatNatalTenure,
  inferStatSymbolId,
  parseCombatStatsFromItem,
  resolveRarityWoodBorder,
  resolveTalismanRoleBadge,
  type ParsedCombatStats,
};

export type FlagTone =
  | "unique" | "equipped" | "warn" | "bound" | "nurture"
  | "natal_active" | "natal_paused" | "info" | "reserved" | "role" | "known";

export interface ItemCardFlag { readonly label: string; readonly tone: FlagTone; }
export interface ItemHeroStat { readonly value: string; readonly label: string; readonly detail?: string; readonly symbolId?: string; }
export interface ItemModifierLine { readonly text: string; readonly rangeText?: string; readonly source?: "affix" | "modifier"; }
export interface ItemGrantedEntry {
  readonly id: string; readonly kind: "art" | "ward" | "reserve_art"; readonly name: string;
  readonly meta?: string; readonly rule?: string; readonly lore?: string; readonly icon?: string; readonly common?: boolean;
}
export interface ItemEffectEntry { readonly name: string; readonly rule?: string; readonly tradeOff?: string; readonly notYetActive?: boolean; }
export interface ItemSetPiece { readonly id: string; readonly name: string; readonly worn: boolean; }
export interface ItemSetBonusTier {
  readonly pieces: number; readonly active: boolean; readonly lines: readonly string[];
  readonly effectName?: string; readonly effectRule?: string;
}
export interface ItemSetInfo {
  readonly id: string; readonly name: string; readonly worn: number; readonly total: number;
  readonly pieces: readonly ItemSetPiece[]; readonly bonuses: readonly ItemSetBonusTier[]; readonly story?: string;
}
export interface ItemNatalInfo { readonly seasons: number; readonly bonusPct: number; readonly paused: boolean; }
export interface ItemPhuBaoInfo { readonly charges: number; readonly maxCharges: number; readonly pipsGlyphs: string; readonly resaleCapNote: string; }
export interface ItemCompareStatRow {
  readonly key: string; readonly label: string; readonly mine: number; readonly equipped: number;
  readonly delta: number; readonly unit: string; readonly direction: "up" | "down" | "eq"; readonly symbolId: string;
}
export interface ItemCombatCompare {
  readonly againstName: string; readonly againstSlot: string; readonly hasBuildContext: boolean;
  readonly deltaPower: number; readonly beforePower: number; readonly afterPower: number;
  readonly matchedArtCount: number; readonly equippedMatchedArtCount: number; readonly rawModifiersMine: number;
  readonly rows: readonly ItemCompareStatRow[];
}

export type ExtendedItemCardDto = Omit<
  ItemCardDto,
  "modifiers" | "granted" | "effects"
> & {
  readonly description?: string | null;
  readonly granted_arts?: readonly string[] | null;
  readonly hero_stats?: ReadonlyArray<{ readonly value: string; readonly label: string; readonly detail?: string }> | null;
  readonly modifiers?: ReadonlyArray<string | { readonly text: string; readonly range_text?: string; readonly source?: string }> | null;
  readonly granted?: ReadonlyArray<string | {
    readonly id?: string; readonly kind?: string; readonly name: string;
    readonly meta?: string; readonly rule?: string; readonly lore?: string; readonly icon?: string; readonly common?: boolean;
  }> | null;
  readonly effects?: ReadonlyArray<string | { readonly name: string; readonly rule?: string; readonly closes?: string; readonly not_run?: boolean }> | null;
  readonly not_run_effects?: readonly string[] | null;
  readonly role_badge?: string | null; readonly capped_offer_note?: string | null;
  readonly compare?: Partial<ItemCombatCompare> | null;
  readonly notes?: readonly string[] | null;
  readonly reserve_lt?: number | null; readonly listing_fee_lt?: number | null;
};

export interface RichItemCardModel {
  readonly rarity: number; readonly rarityLabel: string; readonly rarityBorderVar: string;
  readonly isUnique: boolean; readonly isMythic: boolean; readonly doubleTrim: boolean; readonly showRarityStar: boolean;
  readonly kindLabel: string; readonly subtitle: string; readonly flags: readonly ItemCardFlag[];
  readonly heroStats: readonly ItemHeroStat[]; readonly isJewelleryFocus: boolean;
  readonly modifiers: readonly ItemModifierLine[]; readonly allAffixes: boolean;
  readonly granted: readonly ItemGrantedEntry[]; readonly effects: readonly ItemEffectEntry[];
  readonly setInfo: ItemSetInfo | null; readonly phuBao: ItemPhuBaoInfo | null;
  readonly talismanRoleBadge: string | null; readonly natal: ItemNatalInfo | null;
  readonly reservedSealing: boolean; readonly notes: readonly string[];
  readonly provenance: string | null; readonly lore: string | null; readonly weight: number;
  readonly footerLeft: string; readonly footerRightLt: number; readonly compare: ItemCombatCompare | null;
}

export interface BuildItemCardModelOptions {
  readonly equippedComparison?: ItemCardDto | null;
  readonly setBonuses?: readonly SetBonusDto[];
  readonly wornItems?: readonly ItemCardDto[];
  readonly natalInfo?: ItemNatalInfo | null;
  readonly isSlottedTalisman?: boolean;
  readonly reservedSealing?: boolean;
  readonly catalog?: ItemCatalogBundle;
}

const MOD_KEY_LABELS: Readonly<Record<string, readonly [string, string, string, string]>> = {
  attack_pct: ["Attack", "Tấn công", "攻击", "%"],
  defense_pct: ["Defense", "Phòng thủ", "防御", "%"],
  khi_huyet_pct: ["Health", "Khí huyết", "气血", "%"],
  linh_luc_pct: ["Spirit Qi", "Linh lực", "灵力", "%"],
  than_thuc_pct: ["Divine Sense", "Thần thức", "神识", "%"],
  crit_chance_pct: ["Crit Chance", "Tỷ lệ bạo kích", "暴击率", "%"],
  crit_damage_pct: ["Crit Damage", "Sát thương bạo kích", "暴击伤害", "%"],
  evade_pct: ["Evade", "Né tránh", "闪避", "%"],
  art_speed_pct: ["Art Speed", "Tốc độ thi triển", "施法速度", "%"],
  penetration_pct: ["Penetration", "Xuyên giáp", "穿透", "%"],
  resist_pct: ["Resistance", "Kháng tính", "抗性", "%"],
  stack_effect_pct: ["Stack Effect", "Hiệu lực tầng", "层数效果", "%"],
  health_regen_inc_pct: ["HP Regen", "Hồi khí huyết", "气血回复", "%"],
  linh_luc_regen_inc_pct: ["Qi Regen", "Hồi linh lực", "灵力回复", "%"],
};

function formatCatalogModLine(mod: CatalogModifierRaw, lang: UiLang): string {
  const entry = MOD_KEY_LABELS[mod.key];
  const label = entry !== undefined ? uiText(lang, entry[0], entry[1], entry[2]) : humanizeSlug(mod.key);
  const unit = entry?.[3] ?? (mod.key.endsWith("_pct") ? "%" : "");
  const sign = mod.value > 0 ? "+" : "";
  const scopeText = Array.isArray(mod.scope) && mod.scope.length > 0
    ? ` (${mod.scope.map((s) => humanizeSlug(s)).join(", ")})` : "";
  return `${sign}${mod.value}${unit} ${label}${scopeText}`;
}

function splitAffixRange(raw: string): ItemModifierLine {
  const m = /^(.*?)\s*(\[\s*[^[\]]+\s*\])\s*$/.exec(raw.trim());
  return m !== null
    ? { text: (m[1] ?? raw).trim(), rangeText: (m[2] ?? "").trim(), source: "affix" }
    : { text: raw.trim(), source: "modifier" };
}

/** Builds the complete BG3 item card presentation model from live DTO + catalog enrichment. */
export function buildItemCardModel(
  rawItem: ItemCardDto,
  lang: UiLang,
  options: BuildItemCardModelOptions = {},
): RichItemCardModel {
  const item = rawItem as ExtendedItemCardDto;
  const cat = options.catalog ?? getCachedItemCatalog();
  const lookup = lookupItemCatalogEnrichment(item, lang, cat);
  const rarity = Math.max(0, Math.min(6, Math.trunc(item.rarity)));
  const isUnique = item.unique === true || lookup.named?.unique === true || rarity >= 6;
  const isMythic = isUnique || rarity >= 5;
  const doubleTrim = isMythic || rarity >= 4;
  const rarityBorderVar = resolveRarityWoodBorder(rarity);
  const kindLabel = formatCardKindLabel(item.kind, lang);
  const rLabel = formatItemRarity(rarity, lang);
  const subtitleParts = [rLabel, kindLabel, `G${item.grade}`];
  if (item.tier !== null && item.tier !== undefined && item.tier > 0) {
    subtitleParts.push(uiText(lang, `T${item.tier}`, `Bậc ${item.tier}`, `${item.tier}阶`));
  }
  if (item.qty > 1) subtitleParts.push(`×${formatNum(item.qty, 0, lang)}`);

  const natal: ItemNatalInfo | null = item.is_natal
    ? {
        seasons: options.natalInfo?.seasons ?? item.natal_seasons ?? 0,
        bonusPct: options.natalInfo?.bonusPct ?? item.natal_bonus_pct ?? 0,
        paused: options.natalInfo?.paused ?? item.natal_paused ?? (!item.equipped),
      }
    : null;
  const reservedSealing = options.reservedSealing === true || item.reserved_sealing === true || item.reserved === true;

  const flags: ItemCardFlag[] = [];
  if (isUnique) flags.push({ label: uiText(lang, "Unique", "Độc nhất", "唯一"), tone: "unique" });
  if (item.equipped) flags.push({ label: uiText(lang, "Equipped", "Đang mặc", "已装备"), tone: "equipped" });
  if (natal !== null) {
    flags.push({
      label: natal.paused
        ? uiText(lang, "Natal · Paused", "Bản mệnh · Tạm dừng", "本命 · 暂停")
        : uiText(lang, "Natal · Active", "Bản mệnh · Đang nuôi", "本命 · 温养中"),
      tone: natal.paused ? "natal_paused" : "natal_active",
    });
  }
  if (item.bound) flags.push({ label: uiText(lang, "Bound", "Bản mệnh", "已绑定"), tone: "bound" });
  if (item.consigned) flags.push({ label: uiText(lang, "Consigned", "Ký gửi", "寄售中"), tone: "reserved" });
  if (reservedSealing) flags.push({ label: uiText(lang, "Reserved (Sealing)", "Phong ấn giữ chỗ", "封符占用"), tone: "reserved" });
  if (item.planted) flags.push({ label: uiText(lang, "Planted", "Đang trồng", "种植中"), tone: "info" });
  if (item.overflow) flags.push({ label: uiText(lang, "Overflow", "Vượt tải", "超载"), tone: "warn" });
  flags.push({
    label: item.controlled ? uiText(lang, "Controlled", "Khống chế", "已御使") : uiText(lang, "Uncontrolled", "Chưa khống chế", "未御使"),
    tone: item.controlled ? "info" : "warn",
  });

  const heroStats: ItemHeroStat[] = [];
  if (Array.isArray(item.hero_stats) && item.hero_stats.length > 0) {
    for (const hs of item.hero_stats) {
      heroStats.push({ value: hs.value, label: hs.label, ...(hs.detail !== undefined ? { detail: hs.detail } : {}), symbolId: inferStatSymbolId(`${hs.label} ${hs.detail ?? ""}`) });
    }
  } else {
    const parsed = parseCombatStatsFromItem(item, lang, cat);
    if (parsed.atk > 0) heroStats.push({ value: formatNum(parsed.atk, 0, lang), label: uiText(lang, "ATK", "Tấn công", "攻击"), ...(lookup.base?.damage_type !== undefined ? { detail: lookup.base.damage_type } : {}), symbolId: "sym_atk" });
    if (parsed.def > 0) heroStats.push({ value: formatNum(parsed.def, 0, lang), label: uiText(lang, "DEF", "Phòng thủ", "防御"), symbolId: "sym_def" });
  }
  const isJewelleryFocus = ["accessory", "ring", "necklace"].includes(item.kind.toLowerCase()) && heroStats.length === 0;

  const modifiers: ItemModifierLine[] = [];
  if (Array.isArray(item.modifiers) && item.modifiers.length > 0) {
    for (const m of item.modifiers) {
      if (typeof m === "string") {
        modifiers.push(splitAffixRange(m));
      } else {
        modifiers.push({ text: m.text, ...(m.range_text !== undefined ? { rangeText: m.range_text } : {}), source: m.source === "affix" ? "affix" : "modifier" });
      }
    }
  } else if (item.stat_labels.length > 0) {
    for (const line of item.stat_labels) modifiers.push(splitAffixRange(line));
  } else if (lookup.named?.modifiers !== undefined) {
    for (const mod of lookup.named.modifiers) modifiers.push({ text: formatCatalogModLine(mod, lang), source: "affix" });
  }
  const allAffixes = modifiers.length > 0 && modifiers.every((m) => m.source === "affix");

  const granted: ItemGrantedEntry[] = [];
  if (Array.isArray(item.granted) && item.granted.length > 0) {
    for (const g of item.granted) {
      if (typeof g === "string") {
        granted.push({ id: g, kind: "art", name: g });
      } else {
        granted.push({
          id: g.id ?? g.name,
          kind: g.kind === "ward" || g.kind === "reserve_art" ? g.kind : "art",
          name: g.name,
          ...(g.meta !== undefined ? { meta: g.meta } : {}),
          ...(g.rule !== undefined ? { rule: g.rule } : {}),
          ...(g.lore !== undefined ? { lore: g.lore } : {}),
          ...(g.icon !== undefined ? { icon: g.icon } : {}),
          ...(g.common !== undefined ? { common: g.common } : {}),
        });
      }
    }
  } else {
    for (const a of lookup.named?.arts ?? []) granted.push({ id: a.id ?? a.name, kind: "art", name: a.name, ...(a.rule ? { rule: a.rule } : {}), ...(a.meta ? { meta: a.meta } : {}) });
    for (const w of lookup.named?.wards ?? []) granted.push({ id: w.id ?? w.name, kind: "ward", name: w.name, ...(w.rule ? { rule: w.rule } : {}), ...(w.meta ? { meta: w.meta } : {}) });
    for (const r of lookup.named?.reserve_arts ?? []) granted.push({ id: r.id ?? r.name, kind: "reserve_art", name: r.name, ...(r.rule ? { rule: r.rule } : {}), ...(r.meta ? { meta: r.meta } : {}) });
    if (granted.length === 0 && Array.isArray(item.granted_arts)) {
      for (const artId of item.granted_arts) granted.push({ id: artId, kind: "art", name: humanizeSlug(artId) });
    }
  }

  const notRunSet = new Set((item.not_run_effects ?? []).map((s) => s.trim().toLowerCase()));
  const effects: ItemEffectEntry[] = (item.effects ?? lookup.named?.effects ?? []).map((ef) => {
    if (typeof ef === "string") {
      const ename = ef.trim();
      const notYetActive = notRunSet.has(ename.toLowerCase());
      return { name: ename, ...(notYetActive ? { notYetActive: true } : {}) };
    }
    const ename = ef.name.trim();
    const notYetActive = ef.not_run === true || notRunSet.has(ename.toLowerCase());
    return { name: ename, ...(ef.rule ? { rule: ef.rule } : {}), ...(ef.closes ? { tradeOff: ef.closes } : {}), ...(notYetActive ? { notYetActive: true } : {}) };
  });

  let setInfo: ItemSetInfo | null = null;
  const setId = item.set_id ?? lookup.set?.id ?? null;
  if (setId !== null) {
    const wornTemplates = new Set((options.wornItems ?? []).filter((it) => it.equipped).map((it) => (it.template_id ?? it.id).trim().toLowerCase()));
    if (item.equipped) wornTemplates.add((item.template_id ?? item.id).trim().toLowerCase());
    const matchingBonuses = (options.setBonuses ?? []).filter((b) => b.set_id.toLowerCase() === setId.toLowerCase());
    const catSet = lookup.set;
    const pieces: ItemSetPiece[] = catSet !== null
      ? catSet.pieces.map((pid) => ({ id: pid, name: lookup.pieceNames.get(pid.trim().toLowerCase()) ?? humanizeSlug(pid), worn: wornTemplates.has(pid.trim().toLowerCase()) }))
      : [];
    const wornCount = Math.max(pieces.filter((p) => p.worn).length, matchingBonuses[0]?.worn_pieces ?? (item.equipped ? 1 : 0));
    const totalCount = Math.max(pieces.length, matchingBonuses[matchingBonuses.length - 1]?.required_pieces ?? 2);
    const bonuses: ItemSetBonusTier[] = catSet !== null && catSet.bonuses.length > 0
      ? catSet.bonuses.map((b) => ({ pieces: b.pieces, active: wornCount >= b.pieces, lines: (b.modifiers ?? []).map((m) => formatCatalogModLine(m, lang)), ...(b.effect ? { effectName: b.effect } : {}), ...(b.effect_rule ? { effectRule: b.effect_rule } : {}) }))
      : matchingBonuses.map((b) => ({ pieces: b.required_pieces, active: b.active, lines: b.summary }));
    const setStory = lookup.setL10n?.story ?? catSet?.story;
    setInfo = { id: setId, name: lookup.setL10n?.name ?? catSet?.name ?? matchingBonuses[0]?.set_name ?? humanizeSlug(setId), worn: wornCount, total: totalCount, pieces, bonuses, ...(setStory ? { story: setStory } : {}) };
  }

  const phuBao = buildPhuBaoInfo(item, lang);
  const rawRole = item.role_badge?.trim() ?? "";
  const talismanRoleBadge = rawRole.length > 0 && !rawRole.toLowerCase().includes("used automatically")
    ? rawRole : resolveTalismanRoleBadge(item, lang, options.isSlottedTalisman === true);
  const weight = estimateItemWeight(item, cat);
  const rawSlot = (item.equipped_slot ?? "").trim();
  const slotLabel = rawSlot.length > 0 ? formatCardKindLabel(rawSlot, lang) : "";
  const showSlot = slotLabel.length > 0 && slotLabel.toLowerCase() !== kindLabel.toLowerCase();
  const slotPart = showSlot ? ` · ${slotLabel}` : "";
  const footerLeft = `${kindLabel}${slotPart}${weight > 0 ? ` · ${formatNum(weight, 1, lang)} wt` : ""}`;
  const footerRightLt = item.value_lt > 0 ? item.value_lt : (item.appraised_lt ?? 0);
  const provenance = item.provenance?.trim() || lookup.provenance;
  const rawLore = item.lore?.trim() || item.description?.trim() || lookup.lore;
  const lore = rawLore && rawLore !== setInfo?.story ? rawLore : null;
  const compare = options.equippedComparison !== null && options.equippedComparison !== undefined && options.equippedComparison.id !== item.id
    ? computeItemCombatComparison(options.equippedComparison as ExtendedItemCardDto, item, lang, cat) : null;

  return {
    rarity, rarityLabel: rLabel, rarityBorderVar, isUnique, isMythic, doubleTrim, showRarityStar: doubleTrim,
    kindLabel, subtitle: subtitleParts.join(" · "), flags, heroStats, isJewelleryFocus,
    modifiers, allAffixes, granted, effects, setInfo, phuBao, talismanRoleBadge, natal, reservedSealing,
    notes: item.notes ?? [], provenance, lore, weight, footerLeft, footerRightLt, compare,
  };
}

/** Formats clean plain text for `Ctrl+C` clipboard copy in Inventory (`inventory_window.gd:1731-1740`). */
export function formatItemCopyText(item: ItemCardDto, lang: UiLang, model?: RichItemCardModel): string {
  return formatItemCopyTextFromModel(item, lang, model ?? buildItemCardModel(item, lang));
}
