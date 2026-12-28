/**
 * Pure combat comparison, stat parsing, Phù Bảo pips, talisman role badges,
 * Natal tenure formatting, weight estimation, and `Ctrl+C` copy formatting
 * split from `item_card_model.ts` (`<= 550` LOC).
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import { formatLt, humanizeSlug, rarityLabel, uiText, type UiLang } from "./panel_styles.js";
import {
  getCachedItemCatalog,
  lookupItemCatalogEnrichment,
  type ItemCatalogBundle,
} from "./item_card_catalog.js";
import type {
  ExtendedItemCardDto,
  ItemCombatCompare,
  ItemCompareStatRow,
  ItemPhuBaoInfo,
  RichItemCardModel,
} from "./item_card_model.js";

const ITEM_KIND_LABEL_MAP: Readonly<Record<string, readonly [string, string, string]>> = {
  artifact: ["Artifact", "Pháp khí", "法器"],
  weapon: ["Weapon", "Binh khí", "法兵"],
  armor: ["Armor", "Hộ giáp", "护甲"],
  armour: ["Armor", "Hộ giáp", "护甲"],
  robe: ["Robe", "Đạo bào", "道袍"],
  accessory: ["Accessory", "Phụ kiện", "饰品"],
  relic: ["Relic", "Cổ bảo", "古宝"],
  gear: ["Gear", "Trang bị", "装备"],
  cong_phap: ["Manual", "Công pháp", "功法"],
  manual: ["Manual", "Công pháp", "功法"],
  diagram: ["Diagram", "Trận đồ", "阵图"],
  diagram_manual: ["Diagram Manual", "Trận đồ", "阵图谱"],
  blueprint: ["Blueprint", "Đồ phổ", "图谱"],
  artifact_blueprint: ["Artifact Blueprint", "Đồ phổ pháp bảo", "法宝图谱"],
  pill: ["Pill", "Đan dược", "丹药"],
  herb: ["Herb", "Linh thảo", "灵草"],
  consumable: ["Consumable", "Tiêu hao", "消耗品"],
  talisman: ["Talisman", "Phù lục", "符箓"],
  phu_bao: ["Phù Bảo", "Phù bảo", "符宝"],
  pattern: ["Talisman Pattern", "Phù văn", "符纹"],
  talisman_pattern: ["Talisman Pattern", "Phù văn", "符纹"],
  treasure: ["Treasure", "Bảo vật", "天材地宝"],
  bao_vat: ["Treasure", "Bảo vật", "天材地宝"],
  material: ["Material", "Tài liệu", "灵材"],
  beast_egg: ["Beast Egg", "Trứng Linh Thú", "灵兽蛋"],
  egg: ["Beast Egg", "Trứng Linh Thú", "灵兽蛋"],
  insect_brood: ["Insect Brood", "Trùng Noãn", "虫卵"],
  brood: ["Insect Brood", "Trùng Noãn", "虫卵"],
};

/** Maps rarity tier (`0..6`) onto luminous wood-surface border tokens (covering v1 `1..6`). */
export function resolveRarityWoodBorder(rarity: number): string {
  const r = Math.trunc(rarity);
  if (r >= 6) return "var(--ttd-rarity-wood-6, var(--ttd-gold-underline))";
  const idx = Math.max(0, Math.min(5, r));
  return `var(--ttd-rarity-wood-${idx})`;
}

/** Maps rarity tier (`0..6`) onto localized labels (including v1 tier 6 Mythic/Thánh/圣). */
export function formatItemRarity(rarity: number, lang: UiLang): string {
  if (Math.trunc(rarity) >= 6) return uiText(lang, "Mythic", "Thánh", "圣");
  return rarityLabel(rarity, lang);
}

/** Returns localized item kind display label. */
export function formatCardKindLabel(kind: string, lang: UiLang): string {
  const entry = ITEM_KIND_LABEL_MAP[kind.trim().toLowerCase()];
  return entry !== undefined ? uiText(lang, entry[0], entry[1], entry[2]) : humanizeSlug(kind);
}

/** Formats Natal nurture tenure matching v1 `_RefiningWindow.format_natal_tenure`. */
export function formatNatalTenure(seasons: number, lang: UiLang): string {
  const s = Math.max(0, Math.trunc(seasons));
  if (s === 0) return uiText(lang, "0 seasons", "0 mùa", "0季");
  const years = Math.floor(s / 4);
  const rem = s % 4;
  if (years > 0 && rem > 0) return uiText(lang, `${years}y ${rem}s`, `${years} năm ${rem} mùa`, `${years}年${rem}季`);
  if (years > 0) return uiText(lang, `${years} yr`, `${years} năm`, `${years}年`);
  return uiText(lang, `${rem} seasons`, `${rem} mùa`, `${rem}季`);
}

/** Exact port of `ItemCardView.talisman_role_badge` (never prints "used automatically"). */
export function resolveTalismanRoleBadge(
  item: Pick<ItemCardDto, "kind" | "template_id" | "id" | "is_phu_bao" | "equipped">,
  lang: UiLang,
  isSlotted = false,
): string | null {
  const k = item.kind.trim().toLowerCase();
  const isPb = item.is_phu_bao === true || k === "phu_bao" || (item.template_id ?? "").toLowerCase() === "phu_bao";
  if (k === "talisman_pattern" || k === "pattern") {
    return uiText(lang, "Talisman Pattern · Learn to Craft", "Phù văn · Lĩnh ngộ để chế tạo", "符纹 · 领悟后绘制");
  }
  if (!isPb && k !== "talisman") return null;
  const slotted = isSlotted || item.equipped;
  if (isPb) {
    return slotted
      ? uiText(lang, "Slotted · Safety Latch", "Đã cài · Chốt an toàn", "已装载 · 护命符宝")
      : uiText(lang, "Unslotted · Equip in Combat Tab", "Chưa cài · Trang bị ở tab Chiến đấu", "未装载 · 请在战斗页装备");
  }
  const tpl = (item.template_id ?? item.id).trim().toLowerCase();
  if (["liet_hoa_phu", "canh_kim_phu", "doc_sat_phu", "thiet_cot_phu", "huyen_thuan_phu"].includes(tpl)) {
    return uiText(lang, "Fight Prep · Pre-Battle Stance", "Chuẩn bị chiến · Dùng trước trận", "战前筹备 · 战前贴用");
  }
  if (tpl === "pha_canh") {
    return uiText(lang, "Breakthrough · Tribulation & Realm Gate", "Đột phá · Dùng tại Độ Kiếp / Bình Cảnh", "破境 · 突破与渡劫使用");
  }
  if (["hoa_cau", "kim_cuong", "thanh_tam"].includes(tpl)) {
    return slotted
      ? uiText(lang, "Slotted · Combat Pouch", "Đã cài · Túi phù chiến đấu", "已装载 · 战斗符囊")
      : uiText(lang, "Unslotted · Equip in Combat Tab", "Chưa cài · Trang bị ở tab Chiến đấu", "未装载 · 请在战斗页装备");
  }
  if (tpl === "than_hanh" && slotted) {
    return uiText(lang, "Slotted · Combat Pouch", "Đã cài · Túi phù chiến đấu", "已装载 · 战斗符囊");
  }
  return uiText(lang, "World Utility · Travel & Focus", "Tiện ích · Du hành & Thế giới", "游历辅助 · 行路与专注");
}

/** Builds the `● ● ○` charge pips string & AC-TG-26 resale cap note for Phù Bảo items. */
export function buildPhuBaoInfo(item: ExtendedItemCardDto, lang: UiLang): ItemPhuBaoInfo | null {
  const isPb = item.is_phu_bao === true || item.kind.toLowerCase() === "phu_bao";
  const hasCharges = typeof item.charges === "number" && typeof item.max_charges === "number" && item.max_charges > 0;
  if (!isPb && !hasCharges) return null;
  const cap = Math.max(1, Math.trunc(item.max_charges ?? 3));
  const cur = Math.max(0, Math.min(cap, Math.trunc(item.charges ?? cap)));
  const glyphs = Array.from({ length: cap }, (_, i) => (i < cur ? "●" : "○")).join(" ");
  const ratio = cur / cap;
  const pct = Math.round(ratio * 100);
  const estVal = item.value_lt > 0 ? Math.round(item.value_lt * ratio) : 0;
  const explicitNote = item.capped_offer_note?.trim();
  const resaleCapNote =
    explicitNote && explicitNote.length > 0
      ? explicitNote
      : cur < cap
        ? uiText(
            lang,
            `Capped resale preview: ${cur}/${cap} charges (${pct}% scale${estVal > 0 ? ` · ~${formatLt(estVal, lang)}` : ""}).`,
            `Định giá bán lại giới hạn: ${cur}/${cap} lượt (${pct}% tỷ lệ${estVal > 0 ? ` · ~${formatLt(estVal, lang)}` : ""}).`,
            `转售折算预览：${cur}/${cap}次充能（${pct}%比例${estVal > 0 ? ` · 约${formatLt(estVal, lang)}` : ""}）。`,
          )
        : uiText(
            lang,
            `Resale preview: full ${cur}/${cap} charges (100% offer scale).`,
            `Định giá bán lại: đầy ${cur}/${cap} lượt (100% giá trị).`,
            `转售预览：满充能 ${cur}/${cap}次（100%估价）。`,
          );
  return { charges: cur, maxCharges: cap, pipsGlyphs: glyphs, resaleCapNote };
}

/** Estimates carry weight for sorting and footer metadata when Rust DTO omits `weight`. */
export function estimateItemWeight(item: ExtendedItemCardDto, cat: ItemCatalogBundle = getCachedItemCatalog()): number {
  if (typeof item.weight === "number" && Number.isFinite(item.weight) && item.weight >= 0) return item.weight;
  if (item.consigned) return 0;
  const qty = Math.max(1, item.qty || 1);
  const k = item.kind.trim().toLowerCase();
  const baseWeight = cat.basesById.get((item.template_id ?? "").toLowerCase())?.weight;
  if (typeof baseWeight === "number" && baseWeight > 0) return Math.round((baseWeight / 10) * 10) / 10;
  if (["artifact", "weapon", "armor", "armour", "relic", "gear"].includes(k)) return 2.0;
  if (["beast_egg", "egg", "insect_brood", "brood"].includes(k)) return 1.5 * qty;
  if (k === "treasure" || k === "bao_vat") return 1.0 * qty;
  if (["cong_phap", "manual", "diagram_manual", "artifact_blueprint", "blueprint", "material"].includes(k)) return 0.5 * qty;
  if (k === "herb") return 0.2 * qty;
  if (["pill", "talisman", "phu_bao", "talisman_pattern"].includes(k)) return 0.1 * qty;
  return 0.5 * qty;
}

/** Infers an `InlineSymbol` icon ID from stat text (`item_card_view.gd:_infer_stat_sym`). */
export function inferStatSymbolId(text: string): string {
  const t = text.trim().toLowerCase();
  if (t.length === 0) return "";
  if (t.includes("linh thạch") || t.includes("spirit stone")) return "linh_thach";
  if (t.includes("tu vi") || t.includes("cultivation")) return "tu_vi";
  if (t.includes("thọ nguyên") || t.includes("lifespan")) return "tho_nguyen";
  if (t.includes("thần thức") || t.includes("divine sense")) return "sym_than_thuc";
  if (t.includes("hộ thuẫn") || t.includes("ward")) return "sym_ward";
  if (t.includes("bạo kích") || t.includes("crit")) return "sym_crit";
  if (t.includes("né tránh") || t.includes("dodge") || t.includes("evade")) return "sym_dodge";
  if (t.includes("tốc độ") || t.includes("speed") || t.includes("cooldown")) return "sym_speed";
  if (t.includes("xuyên") || t.includes("penetration") || t.includes("pierc")) return "sym_penetration";
  if (t.includes("hồi phục") || t.includes("regen") || t.includes("heal")) return "sym_regen";
  if (t.includes("khí huyết") || t.includes("health") || t === "hp" || t.includes(" hp")) return "sym_hp";
  if (t.includes("linh lực") || t === "qi" || t.includes(" qi") || t.includes("qi ")) return "sym_qi";
  if (t.includes("tấn công") || t.includes("attack") || t.includes("damage") || /\batk\b/.test(t)) return "sym_atk";
  if (t.includes("phòng thủ") || t.includes("defense") || t.includes("armour") || t.includes("armor") || /\bdef\b/.test(t)) return "sym_def";
  return "";
}

export interface ParsedCombatStats {
  readonly atk: number;
  readonly def: number;
  readonly hp: number;
  readonly qi: number;
  readonly critPct: number;
  readonly evadePct: number;
  readonly speedPct: number;
  readonly atkPct: number;
  readonly defPct: number;
  readonly power: number;
  readonly matchedArtCount: number;
  readonly rawModifierCount: number;
}

function extractFirstNumber(text: string): number | null {
  const m = /([+-]?\d+(?:\.\d+)?)/.exec(text);
  if (m === null) return null;
  const v = Number.parseFloat(m[1] ?? "0");
  return Number.isFinite(v) ? v : null;
}

/** Extracts numeric combat stats (`ATK`, `DEF`, `HP`, `Crit`, `Evade`, `Speed`, `Power`) from DTO + stat_labels + catalog. */
export function parseCombatStatsFromItem(
  item: ExtendedItemCardDto,
  lang: UiLang = "en",
  cat: ItemCatalogBundle = getCachedItemCatalog(),
): ParsedCombatStats {
  const lookup = lookupItemCatalogEnrichment(item, lang, cat);
  const hasExplicitAtk = typeof item.attack === "number" && Number.isFinite(item.attack);
  const hasExplicitDef = typeof item.defense === "number" && Number.isFinite(item.defense);
  let atk = hasExplicitAtk ? item.attack! : 0;
  let def = hasExplicitDef ? item.defense! : 0;
  let hp = 0;
  let qi = 0;
  let critPct = 0;
  let evadePct = 0;
  let speedPct = 0;
  let atkPct = 0;
  let defPct = 0;
  let matchedArtCount = 0;

  if (!hasExplicitAtk && !hasExplicitDef && atk === 0 && def === 0 && lookup.base !== null) {
    const gMult = cat.gradesByRank.get(Math.max(0, Math.min(4, Math.trunc(item.grade))))?.power_mult ?? (1 + item.grade * 0.35);
    const tierIdx = Math.max(0, Math.min(cat.tierPowerScales.length - 1, Math.trunc((item.tier ?? 1) - 1)));
    const tScale = cat.tierPowerScales[tierIdx] ?? 1;
    atk = Math.round((lookup.base.attack ?? 0) * gMult * tScale);
    def = Math.round((lookup.base.defense ?? 0) * gMult * tScale);
  }

  for (const rawLine of item.stat_labels) {
    const low = rawLine.toLowerCase();
    const num = extractFirstNumber(rawLine);
    if (num === null) continue;
    const isPct = rawLine.includes("%");
    if (/\batk\b|tấn công|attack|攻击/.test(low)) {
      if (isPct) atkPct += num; else atk = Math.max(atk, num);
    } else if (/\bdef\b|phòng thủ|defense|防御/.test(low)) {
      if (isPct) defPct += num; else def = Math.max(def, num);
    } else if (/\bhp\b|khí huyết|health|气血/.test(low)) hp += num;
    else if (/\bqi\b|linh lực|灵力/.test(low)) qi += num;
    else if (/crit|bạo kích|暴击/.test(low)) critPct += num;
    else if (/evade|dodge|né tránh|闪避/.test(low)) evadePct += num;
    else if (/speed|tốc độ|速度/.test(low)) speedPct += num;
    if (/sword|blade|fire|ice|water|wood|metal|earth|lightning|wind|ward|kiếm|hỏa|băng|thủy|mộc|kim|thổ|lôi|phong/.test(low)) {
      matchedArtCount += 1;
    }
  }

  for (const m of lookup.named?.modifiers ?? []) {
    if (m.key === "attack_pct" && atkPct === 0) atkPct += m.value;
    if (m.key === "defense_pct" && defPct === 0) defPct += m.value;
    if (m.key === "crit_chance_pct" && critPct === 0) critPct += m.value;
    if (m.key === "evade_pct" && evadePct === 0) evadePct += m.value;
    if (m.key === "art_speed_pct" && speedPct === 0) speedPct += m.value;
    if (Array.isArray(m.scope) && m.scope.length > 0) matchedArtCount = Math.max(matchedArtCount, 1);
  }
  const grantedCount =
    (lookup.named?.arts?.length ?? 0) + (lookup.named?.wards?.length ?? 0) +
    (lookup.named?.reserve_arts?.length ?? 0) + (item.granted?.length ?? 0) + (item.granted_arts?.length ?? 0);
  if (grantedCount > 0) matchedArtCount = Math.max(matchedArtCount, grantedCount);

  const controlFactor = item.controlled ? 1 : 0.6;
  const rawPower =
    (atk * (1 + atkPct / 100) * 1.2 + def * (1 + defPct / 100) * 1.0 +
      hp * 0.4 + qi * 0.35 + critPct * 2.5 + evadePct * 2.2 + speedPct * 1.8) * controlFactor;
  const power = Math.round(rawPower * 10) / 10;
  const rawModifierCount = Math.max(item.stat_labels.length, lookup.named?.modifiers?.length ?? 0);
  return { atk, def, hp, qi, critPct, evadePct, speedPct, atkPct, defPct, power, matchedArtCount, rawModifierCount };
}

/** Computes v1-parity combat comparison (`ATK`, `DEF`, `Δ Power`, `before → after`, `matched_art_count`). */
export function computeItemCombatComparison(
  equipped: ExtendedItemCardDto,
  candidate: ExtendedItemCardDto,
  lang: UiLang,
  cat: ItemCatalogBundle = getCachedItemCatalog(),
): ItemCombatCompare {
  const precomputedRows = candidate.compare?.rows;
  if (candidate.compare !== null && candidate.compare !== undefined && Array.isArray(precomputedRows) && precomputedRows.length > 0) {
    const c = candidate.compare;
    return {
      againstName: c.againstName ?? equipped.name,
      againstSlot: c.againstSlot ?? (equipped.equipped_slot ?? ""),
      hasBuildContext: c.hasBuildContext ?? true,
      deltaPower: c.deltaPower ?? 0,
      beforePower: c.beforePower ?? 0,
      afterPower: c.afterPower ?? 0,
      matchedArtCount: c.matchedArtCount ?? 0,
      equippedMatchedArtCount: c.equippedMatchedArtCount ?? 0,
      rawModifiersMine: c.rawModifiersMine ?? candidate.stat_labels.length,
      rows: precomputedRows,
    };
  }
  const eq = parseCombatStatsFromItem(equipped, lang, cat);
  const cand = parseCombatStatsFromItem(candidate, lang, cat);
  const makeRow = (key: string, label: string, mine: number, prev: number, unit: string, symbolId: string): ItemCompareStatRow => {
    const delta = Math.round((mine - prev) * 10) / 10;
    return {
      key, label, mine: Math.round(mine * 10) / 10, equipped: Math.round(prev * 10) / 10, delta, unit,
      direction: delta > 1e-4 ? "up" : delta < -1e-4 ? "down" : "eq", symbolId,
    };
  };
  const rows: ItemCompareStatRow[] = [];
  if (cand.atk > 0 || eq.atk > 0) rows.push(makeRow("atk", uiText(lang, "ATK", "Công", "攻击"), cand.atk, eq.atk, "", "sym_atk"));
  if (cand.def > 0 || eq.def > 0) rows.push(makeRow("def", uiText(lang, "DEF", "Thủ", "防御"), cand.def, eq.def, "", "sym_def"));
  if (cand.atkPct !== 0 || eq.atkPct !== 0) rows.push(makeRow("atk_pct", uiText(lang, "ATK %", "Công %", "攻击%"), cand.atkPct, eq.atkPct, "%", "sym_atk"));
  if (cand.defPct !== 0 || eq.defPct !== 0) rows.push(makeRow("def_pct", uiText(lang, "DEF %", "Thủ %", "防御%"), cand.defPct, eq.defPct, "%", "sym_def"));
  if (cand.hp > 0 || eq.hp > 0) rows.push(makeRow("hp", uiText(lang, "HP", "Khí huyết", "气血"), cand.hp, eq.hp, "", "sym_hp"));
  if (cand.critPct !== 0 || eq.critPct !== 0) rows.push(makeRow("crit", uiText(lang, "Crit", "Bạo kích", "暴击"), cand.critPct, eq.critPct, "%", "sym_crit"));
  if (cand.evadePct !== 0 || eq.evadePct !== 0) rows.push(makeRow("evade", uiText(lang, "Evade", "Né tránh", "闪避"), cand.evadePct, eq.evadePct, "%", "sym_dodge"));
  if (cand.speedPct !== 0 || eq.speedPct !== 0) rows.push(makeRow("speed", uiText(lang, "Speed", "Tốc độ", "速度"), cand.speedPct, eq.speedPct, "%", "sym_speed"));

  return {
    againstName: equipped.name,
    againstSlot: equipped.equipped_slot ?? "",
    hasBuildContext: true,
    deltaPower: Math.round((cand.power - eq.power) * 10) / 10,
    beforePower: eq.power,
    afterPower: cand.power,
    matchedArtCount: cand.matchedArtCount,
    equippedMatchedArtCount: eq.matchedArtCount,
    rawModifiersMine: cand.rawModifierCount,
    rows,
  };
}

/** Formats clean plain text for `Ctrl+C` clipboard copy in Inventory (`inventory_window.gd:1731-1740`). */
export function formatItemCopyTextFromModel(item: ItemCardDto, lang: UiLang, m: RichItemCardModel): string {
  const lines: string[] = [`${item.name} (${m.subtitle})`];
  if (m.heroStats.length > 0) {
    lines.push(m.heroStats.map((h) => `${h.label} ${h.value}${h.detail ? ` (${h.detail})` : ""}`).join(" · "));
  }
  if (m.modifiers.length > 0) {
    lines.push(...m.modifiers.map((mod) => `${mod.text}${mod.rangeText ? ` ${mod.rangeText}` : ""}`));
  }
  if (m.granted.length > 0) {
    lines.push(...m.granted.map((g) => `[${g.kind.toUpperCase()}] ${g.name}${g.rule ? `: ${g.rule}` : ""}`));
  }
  if (m.effects.length > 0) {
    lines.push(...m.effects.map((e) => `${e.name}${e.rule ? `: ${e.rule}` : ""}${e.tradeOff ? ` (Trade-off: ${e.tradeOff})` : ""}`));
  }
  if (m.setInfo !== null) lines.push(`${m.setInfo.name} (${m.setInfo.worn}/${m.setInfo.total})`);
  if (m.provenance !== null) lines.push(m.provenance);
  if (m.lore !== null) lines.push(m.lore);
  lines.push(`${m.footerLeft} — ${formatLt(m.footerRightLt, lang)}`);
  return lines.join("\n");
}
