/**
 * Pure formatting, localization, medallion CSS sprite crop, and viewport-safe floating
 * placement helpers for v1-faithful PoE-style Dao Do / 301-Way / Cluster Mastery hover cards.
 * Zero React, zero DOM, zero Three.js, zero raw `#hex`/`rgb`/`hsl` literals.
 */

import type { DaoScaledModDto } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import {
  CATEGORY_FALLBACKS, CATEGORY_POOLS, ELEMENT_POOLS, ELEMENT_START_KEYS,
  HARD_FALLBACK_KEY, type DaoIconsCatalog, type WayIconContext,
} from "../../../render/dao_do/medallion_tables.js";
import {
  NODE_KIND_KEYSTONE, NODE_KIND_NOTABLE, NODE_KIND_ROAD, NODE_KIND_START,
  type DaoCameraState, type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import { humanizeSlug } from "../../components/panel_styles.js";

type StatUnit = "pct" | "flat" | "years" | "flag";
interface StatSpec { readonly en: string; readonly vi: string; readonly zh: string; readonly unit: StatUnit; readonly d?: number; }

const s = (en: string, vi: string, zh: string, unit: StatUnit, d?: number): StatSpec =>
  d !== undefined ? { en, vi, zh, unit, d } : { en, vi, zh, unit };

/** Comprehensive stat dictionary covering every key in `character_stat_labels.json` & `dao_do_map.json`. */
const STAT_SPECS: Readonly<Record<string, StatSpec>> = {
  cultivation_speed_pct: s("Cultivation Speed", "Tốc Độ Tu Luyện", "修炼速度", "pct", 1),
  cultivation_speed_per_element_pct: s("Cultivation Speed / Element", "Tốc Độ Tu Luyện / Hành", "每灵根修炼速度", "pct", 1),
  attack_pct: s("Attack", "Công Kích", "攻击", "pct", 1),
  defense_pct: s("Defense", "Phòng Ngự", "防御", "pct", 1),
  khi_huyet_pct: s("Max Health", "Khí Huyết", "气血上限", "pct", 1),
  linh_luc_pct: s("Max Qi", "Linh Lực", "灵力上限", "pct", 1),
  than_thuc_pct: s("Divine Sense", "Thần Thức", "神识", "pct", 1),
  tam_ma_resist_pct: s("Heart Demon Resist", "Kháng Tâm Ma", "心魔抗性", "pct", 1),
  dan_doc_resist_pct: s("Pill Toxicity Resist", "Kháng Đan Độc", "丹毒抗性", "pct", 1),
  dan_doc_decay: s("Pill Toxicity Decay / Season", "Tiêu Đan Độc / Mùa", "每季丹毒消退", "flat", 2),
  dan_doc_no_penalty: s("Pill toxicity no longer weakens pills", "Đan độc không còn làm giảm dược lực đan dược", "丹毒不再削弱丹药效果", "flag"),
  pill_effect_pct: s("Pill Effect", "Hiệu Quả Đan Dược", "丹药效果", "pct", 1),
  herb_growth_pct: s("Herb Growth", "Tốc Độ Linh Dược", "灵药生长", "pct", 1),
  field_plots: s("Spirit Field Plots", "Ô Linh Điền", "灵田地块", "flat", 0),
  alchemy_success: s("Alchemy Success", "Tỷ Lệ Luyện Đan", "炼丹成功率", "pct", 1),
  alchemy_yield: s("Pills / Brew", "Số Đan Mỗi Lò", "每炉出丹数", "flat", 0),
  breakthrough_chance: s("Breakthrough Chance", "Tỷ Lệ Đột Phá", "突破几率", "pct", 1),
  lifespan_years: s("Lifespan", "Thọ Nguyên", "寿元", "years", 1),
  lifespan_pct: s("Lifespan", "Thọ Nguyên", "寿元", "pct", 1),
  density_bonus: s("Spiritual Qi Density", "Mật Độ Linh Khí", "灵气浓度", "flat", 2),
  artifact_power_pct: s("Artifact Power", "Uy Lực Pháp Bảo", "法宝威力", "pct", 1),
  artifact_attack_pct: s("Artifact Attack", "Công Kích Pháp Bảo", "法宝攻击", "pct", 1),
  artifact_defense_pct: s("Artifact Defense", "Phòng Ngự Pháp Bảo", "法宝防御", "pct", 1),
  element_affinity_pct: s("Element Match Bonus", "Tương Hợp Ngũ Hành", "五行相合加成", "pct", 1),
  than_thuc_cost_pct: s("Divine Sense Cost", "Tiêu Hao Thần Thức", "神识消耗", "pct", 1),
  single_artifact: s("Only one Artifact, much stronger", "Chỉ dùng một Pháp Bảo, uy lực tăng mạnh", "仅御一件法宝，威力大增", "flag"),
  artifact_slots: s("Extra Artifact Slots", "Ô Pháp Bảo Thêm", "额外法宝位", "flat", 0),
  mission_income_pct: s("Mission Income", "Thu Nhập Nhiệm Vụ", "任务收益", "pct", 1),
  travel_speed_pct: s("Travel Speed", "Tốc Độ Di Chuyển", "赶路速度", "pct", 1),
  stealth: s("Stealth", "Ẩn Thân", "隐匿", "flat", 1),
  refining_success: s("Refining Success", "Tỷ Lệ Luyện Bảo", "炼器成功率", "pct", 1),
  refining_furnace: s("Earth-Fire Furnace Level", "Cấp Địa Hỏa Lò", "地火炉等级", "flat", 0),
  formation_power_pct: s("Formation Strength", "Uy Lực Trận Pháp", "阵法强度", "pct", 1),
  safe_failure: s("Failed breakthroughs cost no Tu Vi, half Heart Demon", "Đột phá thất bại không mất Tu Vi, giảm nửa Tâm Ma", "突破失败不损修为，心魔减半", "flag"),
  co_duyen_pct: s("Serendipity Frequency", "Tần Suất Cơ Duyên", "机缘频率", "pct", 1),
  qi_deviation_pct: s("Qi Deviation Chance", "Nguy Cơ Tẩu Hỏa", "走火入魔几率", "pct", 1),
  ngo_tinh: s("Ngộ tính", "Ngộ tính", "悟性", "flat", 2),
  can_cot: s("Căn cốt", "Căn cốt", "根骨", "flat", 2),
  than_hon: s("Thần hồn", "Thần hồn", "神魂", "flat", 2),
  khi_van: s("Khí vận", "Khí vận", "气运", "flat", 2),
  dao_tam: s("Đạo tâm", "Đạo tâm", "道心", "flat", 2),
  mi_luc: s("Mị lực", "Mị lực", "魅力", "flat", 2),
  accuracy_pct: s("Accuracy", "Độ Chính Xác", "命中", "pct", 2),
  art_cost_health_pct: s("Art Health Cost", "Tiêu Hao Khí Huyết Chiêu Thức", "法术气血消耗", "pct", 2),
  art_cost_pct: s("Art Cost", "Tiêu Hao Linh Lực Chiêu Thức", "法术消耗", "pct", 2),
  art_speed_pct: s("Art Speed", "Tốc Độ Thi Triển", "施法速度", "pct", 2),
  basic_speed_pct: s("Basic Attack Speed", "Tốc Độ Đánh Thường", "普攻速度", "pct", 2),
  beast_slots: s("Beast Slots", "Ô Linh Thú", "灵兽位", "flat", 0),
  block_rating: s("Block Rating", "Chặn Đòn", "格挡值", "flat", 2),
  body_shield_pct: s("Body Shield", "Hộ Thể", "护体", "pct", 2),
  bonus_slots: s("Art Slots", "Ô Chiêu Thức", "功法招式位", "flat", 0),
  cast_ward_duration_pct: s("Ward Duration", "Thời Lượng Hộ Thuẫn", "护盾持续", "pct", 2),
  companion_health_pct: s("Companion Vitality", "Khí Huyết Đồng Hành", "同伴气血", "pct", 2),
  companion_power_pct: s("Companion Power", "Uy Lực Đồng Hành", "同伴威力", "pct", 2),
  companion_speed_pct: s("Companion Speed", "Tốc Độ Đồng Hành", "同伴速度", "pct", 2),
  convert_pct: s("Damage Conversion", "Chuyển Hóa Sát Thương", "伤害转化", "pct", 2),
  crit_chance_pct: s("Crit Chance", "Tỷ Lệ Bạo Kích", "暴击率", "pct", 2),
  crit_damage_pct: s("Crit Damage", "Sát Thương Bạo Kích", "暴击伤害", "pct", 2),
  curse_effect_pct: s("Curse Effect", "Hiệu Quả Nguyền Rủa", "诅咒效果", "pct", 2),
  escape_pct: s("Escape Chance", "Tỷ Lệ Thoát Thân", "脱身几率", "pct", 2),
  evade_pct: s("Evade", "Né Tránh", "闪避", "pct", 2),
  formation_upkeep_pct: s("Formation Upkeep", "Duy Trì Trận Pháp", "阵法维持", "pct", 2),
  free_slots: s("Free Slots", "Ô Trống", "空余槽位", "flat", 2),
  healing_pct: s("Healing", "Hồi Phục", "治疗效果", "pct", 2),
  healing_taken_pct: s("Healing Taken", "Hồi Phục Nhận Được", "受治疗效果", "pct", 2),
  health_regen_inc_pct: s("Increased Health Regen", "Tăng Hồi Khí Huyết", "气血回复提升", "pct", 2),
  health_regen_pct: s("Health Regen /s", "Hồi Khí Huyết /s", "每秒气血回复", "pct", 2),
  leech_health_pct: s("Health Leech", "Hút Khí Huyết", "气血吸取", "pct", 2),
  leech_linh_luc_pct: s("Qi Leech", "Hút Linh Lực", "灵力吸取", "pct", 2),
  linh_luc_on_crit_pct: s("Qi on Crit", "Hồi Linh Lực Khi Bạo Kích", "暴击回灵", "pct", 2),
  linh_luc_on_hit_pct: s("Qi on Hit", "Hồi Linh Lực Khi Trúng Đòn", "命中回灵", "pct", 2),
  linh_luc_regen_inc_pct: s("Increased Qi Regen", "Tăng Hồi Linh Lực", "灵力回复提升", "pct", 2),
  linh_luc_regen_pct: s("Qi Regen /s", "Hồi Linh Lực /s", "每秒灵力回复", "pct", 2),
  pierce_pct: s("Armor Pierce", "Xuyên Giáp", "破甲", "pct", 2),
  pill_quality_chance: s("Pill Quality Chance", "Tỷ Lệ Phẩm Chất Đan", "成丹品质几率", "flat", 2),
  recharge_delay_pct: s("Recharge Delay", "Độ Trễ Hồi Phục", "充能延迟", "pct", 2),
  refine_grade_chance: s("Refine Grade Chance", "Tỷ Lệ Phẩm Cấp Luyện Bảo", "炼器品质几率", "flat", 2),
  reserve_eff_pct: s("Reservation Efficiency", "Hiệu Suất Dự Trữ", "保留效率", "pct", 2),
  resist_pct: s("Resistance", "Kháng Tính", "抗性", "flat", 2),
  resist_pen_pct: s("Resistance Penetration", "Xuyên Kháng", "抗性穿透", "flat", 2),
  soul_res_pct: s("Soul Resistance", "Kháng Thần Hồn", "神魂抗性", "pct", 2),
  stack_duration_pct: s("Stack Duration", "Thời Lượng Cộng Dồn", "层数持续", "pct", 2),
  stack_effect_pct: s("Stack Effect", "Hiệu Quả Cộng Dồn", "层数效果", "pct", 2),
  stack_grant: s("Bonus Stack Granted", "Cộng Dồn Tăng Thêm", "额外施加层数", "flat", 2),
  status_duration_pct: s("Status Duration", "Thời Lượng Trạng Thái", "状态持续", "pct", 2),
  status_resist_pct: s("Status Resist", "Kháng Trạng Thái", "状态抗性", "pct", 2),
  swarm_control_pct: s("Swarm Control Budget", "Khống Chế Đàn Trùng", "灵虫统御上限", "pct", 2),
  talisman_altar: s("Talisman Altar Level", "Cấp Phù Án", "符案等级", "flat", 0),
  talisman_ink_pct: s("Talisman Ink Cost", "Tiêu Hao Mực Phù", "符墨消耗", "pct", 2),
  talisman_keep_pct: s("Talisman Preservation", "Bảo Toàn Phù Lục", "符箓保留", "pct", 1),
  talisman_power_pct: s("Talisman Power", "Uy Lực Phù Lục", "符箓威力", "pct", 2),
  talisman_stock: s("Talisman Fight Stock", "Phù Mang Vào Trận", "战斗携符数", "flat", 0),
  talisman_success: s("Talisman Success", "Tỷ Lệ Họa Phù", "画符成功率", "pct", 1),
  taming_chance: s("Taming Chance", "Tỷ Lệ Thuần Thú", "驯兽几率", "flat", 2),
  timer_resist_pct: s("Timer Resist", "Kháng Thời Hạn", "时限抗性", "pct", 2),
  ward_bill_pct: s("Ward Upkeep", "Tiêu Hao Hộ Thuẫn", "护盾维持", "pct", 2),
  ward_efficiency_pct: s("Ward Efficiency", "Hiệu Suất Hộ Thuẫn", "护盾效率", "pct", 2),
  x_soul: s("Soul Damage Multiplier", "Bội Số Sát Thương Thần Hồn", "神魂伤害倍率", "flat", 2),
};

const SCOPE_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  kim: ["Metal", "Kim", "金"], metal: ["Metal", "Kim", "金"],
  moc: ["Wood", "Mộc", "木"], wood: ["Wood", "Mộc", "木"],
  thuy: ["Water", "Thủy", "水"], water: ["Water", "Thủy", "水"],
  hoa: ["Fire", "Hỏa", "火"], fire: ["Fire", "Hỏa", "火"],
  tho: ["Earth", "Thổ", "土"], earth: ["Earth", "Thổ", "土"],
  bang: ["Ice", "Băng", "冰"], cold: ["Ice", "Băng", "冰"], ice: ["Ice", "Băng", "冰"],
  loi: ["Thunder", "Lôi", "雷"], lightning: ["Thunder", "Lôi", "雷"],
  phong: ["Wind", "Phong", "风"], wind: ["Wind", "Phong", "风"],
  quang: ["Light", "Quang", "光"], light: ["Light", "Quang", "光"],
  am: ["Dark", "Ám", "暗"], dark: ["Dark", "Ám", "暗"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"], chaos: ["Chaos", "Hỗn Độn", "混沌"],
  physical: ["Physical", "Vật Lý", "物理"], over_time: ["Over Time", "Theo Thời Gian", "持续"],
  sword: ["Sword", "Kiếm", "剑"], bow: ["Bow", "Cung", "弓"], palm: ["Palm", "Chưởng", "掌"],
  burn: ["Burn", "Thiêu Đốt", "灼烧"], poison: ["Poison", "Độc", "剧毒"],
  pill: ["Pill", "Đan Dược", "丹药"], talisman: ["Talisman", "Phù Lục", "符箓"],
  formation: ["Formation", "Trận Pháp", "阵法"], companion: ["Companion", "Đồng Hành", "同伴"],
  buff: ["Buff", "Tăng Ích", "增益"], debuff: ["Debuff", "Suy Yếu", "减益"],
  curse: ["Curse", "Nguyền Rủa", "诅咒"], force: ["Force", "Lực Đạo", "力道"],
  quick: ["Quick", "Tốc Chiến", "迅捷"], slow: ["Slow", "Trì Hoãn", "迟缓"],
};

function fmtSigned(value: number, maxDecimals: number): string {
  const safe = Number.isFinite(value) ? value : 0;
  const rounded = maxDecimals <= 0 ? Math.round(Math.abs(safe)) : Number(Math.abs(safe).toFixed(maxDecimals));
  return `${safe < 0 && rounded > 0 ? "-" : "+"}${rounded}`;
}

function fmtPlain(value: number, maxDecimals = 1): string {
  return String(Number((Number.isFinite(value) ? value : 0).toFixed(maxDecimals)));
}

/** Localizes a Dao Do / 301-Way node kind into EN/VI/ZH (never raw slugs). */
export function formatDaoKindLabel(nodeKind: string, locale: SupportedUiLocale = "en"): string {
  const k = nodeKind.trim().toLowerCase();
  if (k === "start") return trUiText(locale, "Dao Source", "Đạo Nguyên", "道源");
  if (k === "keystone") return trUiText(locale, "Keystone", "Then Chốt", "核心");
  if (k === "capstone") return trUiText(locale, "Capstone", "Đỉnh Cao", "顶点");
  if (k === "notable") return trUiText(locale, "Notable", "Nút Lớn", "要穴");
  if (k === "road") return trUiText(locale, "Road", "Đạo Lộ", "道脉");
  if (k === "major") return trUiText(locale, "Major", "Đại Hiệu Ứng", "主效");
  if (k === "minor") return trUiText(locale, "Minor", "Tiểu Hiệu Ứng", "次效");
  if (k === "enabler") return trUiText(locale, "Enabler", "Khởi Dẫn", "启引");
  return trUiText(locale, "Small Mark", "Tiểu Đạo Văn", "小道纹");
}

/** Resolves a player-facing title for any Dao Do node, replacing empty `""` or `"Đạo văn"`. */
export function resolveDaoNodeTitle(
  rawName: string | null | undefined,
  nodeKind: string,
  locale: SupportedUiLocale = "en",
): string {
  const trimmed = (rawName ?? "").trim();
  const low = trimmed.toLowerCase();
  if (trimmed.length > 0 && low !== "đạo văn" && low !== "dao van") return trimmed;
  const k = nodeKind.trim().toLowerCase();
  if (k === "start") return trUiText(locale, "Dao Source", "Đạo Nguyên", "道源");
  if (k === "keystone") return trUiText(locale, "Keystone", "Then Chốt", "核心");
  if (k === "capstone") return trUiText(locale, "Capstone", "Đỉnh Cao", "顶点");
  if (k === "notable") return trUiText(locale, "Notable", "Nút Lớn", "要穴");
  if (k === "road") return trUiText(locale, "Road", "Đạo Lộ", "道脉");
  if (k === "small" || k === "s") return trUiText(locale, "Small Mark (Đạo Văn)", "Tiểu Đạo Văn", "小道纹");
  return trUiText(locale, "Dao Mark", "Đạo Văn", "道纹");
}

/** Localizes an element or variant slug (`hoa`, `kim`, `hon_don`, etc.). */
export function formatElementName(element: string, locale: SupportedUiLocale = "en"): string {
  const hit = SCOPE_LABELS[element.trim().toLowerCase()];
  return hit !== undefined ? trUiText(locale, hit[0], hit[1], hit[2]) : humanizeSlug(element.trim().toLowerCase());
}

/** Localizes one scope token, handling conversion arrows such as `physical>fire`. */
export function formatScopeToken(token: string, locale: SupportedUiLocale = "en"): string {
  const clean = token.trim().toLowerCase();
  if (clean.length === 0) return "";
  if (clean.includes(">")) {
    return clean.split(">").map((part) => formatScopeToken(part, locale)).filter((p) => p.length > 0).join(" → ");
  }
  const hit = SCOPE_LABELS[clean];
  return hit !== undefined ? trUiText(locale, hit[0], hit[1], hit[2]) : humanizeSlug(clean);
}

/** Formats an array of scope tags as `(Fire, Debuff)` or `""` when empty. */
export function formatScopeTags(scopes: readonly string[] | null | undefined, locale: SupportedUiLocale = "en"): string {
  if (!scopes || scopes.length === 0) return "";
  const parts = scopes.map((tok) => formatScopeToken(tok, locale)).filter((p) => p.length > 0);
  return parts.length > 0 ? `(${parts.join(", ")})` : "";
}

/** Formats one scaled stat modifier in v1 PoE-card style (`+4% Attack (Fire)`, `+0.46 Căn cốt`, flag stats). */
export function formatScaledModLine(
  mod: Pick<DaoScaledModDto, "stat" | "value"> & { readonly scope?: readonly string[] },
  locale: SupportedUiLocale = "en",
): string {
  const key = mod.stat.trim().toLowerCase();
  const spec = STAT_SPECS[key];
  const scopeSuffix = formatScopeTags(mod.scope, locale);
  const attach = (base: string): string => (scopeSuffix.length > 0 ? `${base} ${scopeSuffix}` : base);
  if (spec !== undefined) {
    const label = trUiText(locale, spec.en, spec.vi, spec.zh);
    if (spec.unit === "flag") return attach(label);
    const num = fmtSigned(mod.value, spec.d ?? (spec.unit === "pct" ? 1 : 2));
    if (spec.unit === "pct") return attach(`${num}% ${label}`);
    if (spec.unit === "years") return attach(`${num} ${trUiText(locale, "yrs", "năm", "年")} ${label}`);
    return attach(`${num} ${label}`);
  }
  if (key.endsWith("_pct")) return attach(`${fmtSigned(mod.value, 2)}% ${humanizeSlug(key.slice(0, -4))}`);
  return attach(`${fmtSigned(mod.value, 2)} ${humanizeSlug(key)}`);
}

/** Name of a stat key without a value (`khi_huyet_pct` -> `Max Health`), for theme pills. */
export function formatDaoStatName(statKey: string, locale: SupportedUiLocale = "en"): string {
  const key = statKey.trim().toLowerCase();
  const spec = STAT_SPECS[key];
  return spec !== undefined ? trUiText(locale, spec.en, spec.vi, spec.zh) : humanizeSlug(key.replace(/_pct$/, ""));
}

/** Resolves bracketed raw scope tokens (`[hoa]`, `[physical>fire]`) in pre-formatted text lines. */
export function formatStatTextLine(rawLine: string, locale: SupportedUiLocale = "en"): string {
  if (!rawLine.includes("[")) return rawLine;
  return rawLine.replace(/\[([a-z0-9_,>-]+)\]/gi, (match, inner: string) => {
    const parts = inner.split(",").map((t) => formatScopeToken(t, locale)).filter((p) => p.length > 0);
    return parts.length > 0 ? `(${parts.join(", ")})` : match;
  });
}

/** Formats a road node purity grant (`+2 Fire purity`). */
export function formatPurityGrantLine(element: string, amount: number, locale: SupportedUiLocale = "en"): string {
  const el = formatElementName(element, locale);
  const num = fmtSigned(amount, 1);
  return trUiText(locale, `${num} ${el} purity`, `${num} độ thuần ${el}`, `${num} ${el}纯度`);
}

/** Formats a route purity preview (`Fire 34 → 36`). */
export function formatPurityPreviewLine(element: string, now: number, after: number, locale: SupportedUiLocale = "en"): string {
  return `${formatElementName(element, locale)} ${fmtPlain(now, 1)} → ${fmtPlain(after, 1)}`;
}

/** Formats singular/plural Dao point counts in EN/VI/ZH. */
export function formatPointsCount(count: number, locale: SupportedUiLocale = "en"): string {
  const n = Math.max(0, Math.round(count));
  if (locale === "vi") return `${n} điểm`;
  if (locale === "zh_CN") return `${n} 点`;
  return n === 1 ? "1 point" : `${n} points`;
}

export interface MedallionSpriteCssStyle {
  readonly backgroundImage: string;
  readonly backgroundSize: string;
  readonly backgroundPosition: string;
  readonly backgroundRepeat: "no-repeat";
  readonly width: string;
  readonly height: string;
  readonly frameKind: string;
  readonly iconKey: string;
}

const roundPx = (val: number): number => Math.round(val * 100) / 100;

function buildSpriteCssFromKey(
  iconsCatalog: DaoIconsCatalog,
  iconKey: string,
  frameKind: string,
  sizePx: number,
): MedallionSpriteCssStyle | null {
  const rect = iconsCatalog.atlas.get(iconKey);
  const sheet = rect !== undefined ? iconsCatalog.sheets[rect.sheetIndex] : undefined;
  if (rect === undefined || rect.size <= 0 || sheet === undefined || sheet.width <= 0 || sheet.height <= 0) return null;
  const ratio = sizePx / rect.size;
  return {
    backgroundImage: `url("${sheet.url}")`,
    backgroundSize: `${roundPx(sheet.width * ratio)}px ${roundPx(sheet.height * ratio)}px`,
    backgroundPosition: `${roundPx(-rect.x * ratio)}px ${roundPx(-rect.y * ratio)}px`,
    backgroundRepeat: "no-repeat",
    width: `${sizePx}px`,
    height: `${sizePx}px`,
    frameKind,
    iconKey,
  };
}

/** Computes a crisp CSS background sprite crop from `icons.json` for a main Dao Do node. */
export function resolveMedallionSpriteStyle(
  iconsCatalog: DaoIconsCatalog | null | undefined,
  rawId: number,
  sizePx: number,
): MedallionSpriteCssStyle | null {
  if (!iconsCatalog || sizePx <= 0) return null;
  const rec = iconsCatalog.nodes.get(rawId);
  return rec !== undefined ? buildSpriteCssFromKey(iconsCatalog, rec.iconKey, rec.frameKind, sizePx) : null;
}

function fnv1a(text: string): number {
  let h = 2166136261;
  for (let i = 0; i < text.length; i += 1) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 16777619) & 0x7fffffff;
  }
  return h;
}

function frameKindFromCode(kc: number): string {
  if (kc === NODE_KIND_START) return "start";
  if (kc === NODE_KIND_KEYSTONE) return "keystone";
  if (kc === NODE_KIND_NOTABLE) return "notable";
  return kc === NODE_KIND_ROAD ? "road" : "small";
}

/** Computes a deterministic CSS sprite crop from `icons.json` for a 301-Way node (zero WebGL). */
export function resolveWayMedallionSpriteStyle(
  iconsCatalog: DaoIconsCatalog | null | undefined,
  wayMeta: WayIconContext | null | undefined,
  rawId: number,
  kindCode: number,
  label: string,
  primaryStat: string | null,
  sizePx: number,
): MedallionSpriteCssStyle | null {
  if (!iconsCatalog || !wayMeta || iconsCatalog.sheets.length === 0 || sizePx <= 0) return null;
  const wid = wayMeta.wayId.trim().toLowerCase();
  const cat = wayMeta.category.trim().toLowerCase();
  const elemKey =
    ELEMENT_START_KEYS[wid] !== undefined
      ? wid
      : wayMeta.element !== null && ELEMENT_START_KEYS[wayMeta.element.toLowerCase()] !== undefined
        ? wayMeta.element.toLowerCase()
        : "";
  const frameKind = frameKindFromCode(kindCode);
  const catFb = CATEGORY_FALLBACKS[cat] ?? HARD_FALLBACK_KEY;
  const mk = (k: string, fk: string): MedallionSpriteCssStyle | null => buildSpriteCssFromKey(iconsCatalog, k, fk, sizePx);

  if (kindCode === NODE_KIND_START) {
    const startKey = elemKey !== "" ? ELEMENT_START_KEYS[elemKey] : undefined;
    return (startKey !== undefined ? mk(startKey, "start") : null) ?? mk(catFb, "start") ?? mk(HARD_FALLBACK_KEY, "start");
  }
  if (kindCode === NODE_KIND_KEYSTONE) {
    const pool = [
      ...(ELEMENT_POOLS[elemKey] ?? []).filter((k) => k.startsWith("keystone_")),
      ...(CATEGORY_POOLS[cat] ?? []).filter((k) => k.startsWith("keystone_")),
    ];
    const active = pool.length >= 4 ? Array.from(new Set(pool)) : iconsCatalog.keystones;
    const pick = active.length > 0 ? active[fnv1a(`${wid}|cap|${rawId}|${label}`) % active.length] : undefined;
    return (pick !== undefined ? mk(pick, "keystone") : null) ?? mk(catFb, "keystone");
  }
  if (kindCode === NODE_KIND_ROAD || frameKind === "small") {
    if (primaryStat && iconsCatalog.atlas.has(`statc_${primaryStat}_small`)) {
      const hit = mk(`statc_${primaryStat}_small`, "small");
      if (hit !== null) return hit;
    }
    if (kindCode === NODE_KIND_ROAD) {
      const hit = mk(`road_${elemKey !== "" ? elemKey : "hub"}_${fnv1a(`${wid}|${rawId}`) % 2}`, "road") ?? mk("road_hub_0", "road");
      if (hit !== null) return hit;
    }
    const pick = iconsCatalog.statc.length > 0 ? iconsCatalog.statc[fnv1a(`${wid}|small|${rawId}|${cat}`) % iconsCatalog.statc.length] : undefined;
    if (pick !== undefined) { const hit = mk(pick, "small"); if (hit !== null) return hit; }
  }
  const poolN = Array.from(new Set([
    ...(ELEMENT_POOLS[elemKey] ?? []).filter((k) => k.startsWith("note_") || k.startsWith("effect_")),
    ...(CATEGORY_POOLS[cat] ?? []).filter((k) => k.startsWith("note_") || k.startsWith("effect_") || k.startsWith("cap_")),
  ]));
  const activeN = poolN.length > 0 ? poolN : [...iconsCatalog.effects, ...iconsCatalog.notables.slice(0, 64)];
  const pickN = activeN.length > 0 ? activeN[fnv1a(`${wid}|notable|${rawId}|${label}`) % activeN.length] : undefined;
  return (pickN !== undefined ? mk(pickN, "notable") : null) ?? mk(catFb, frameKind) ?? mk(HARD_FALLBACK_KEY, frameKind);
}

export interface FloatingCardPoint { readonly x: number; readonly y: number; }
export interface FloatingCardSize { readonly width: number; readonly height: number; }
export interface FloatingCardRect { readonly x: number; readonly y: number; readonly width: number; readonly height: number; }
export interface FloatingCardPosition { readonly left: number; readonly top: number; }

const clampVal = (v: number, lo: number, hi: number): number => (hi < lo ? lo : Math.min(hi, Math.max(lo, v)));

function overlapArea(x: number, y: number, w: number, h: number, rects: readonly FloatingCardRect[], pad: number): number {
  let total = 0;
  for (const r of rects) {
    if (r.width <= 0 || r.height <= 0) continue;
    const ox = Math.min(x + w, r.x + r.width + pad) - Math.max(x, r.x - pad);
    const oy = Math.min(y + h, r.y + r.height + pad) - Math.max(y, r.y - pad);
    if (ox > 0 && oy > 0) total += ox * oy;
  }
  return total;
}

/** Places a floating card beside `anchor` inside `stageRect`, flipping left/above and avoiding Minimap/Zoom rects. */
export function computeFloatingCardPosition(
  anchor: FloatingCardPoint,
  cardSize: FloatingCardSize,
  stageRect: FloatingCardSize,
  avoidRects: readonly FloatingCardRect[] = [],
  margin = 12,
  offset: FloatingCardPoint = { x: 22, y: 18 },
): FloatingCardPosition {
  const w = Math.min(Math.max(cardSize.width, 120), Math.max(120, stageRect.width - margin * 2));
  const h = Math.min(Math.max(cardSize.height, 48), Math.max(48, stageRect.height - margin * 2));
  const maxX = Math.max(margin, stageRect.width - w - margin);
  const maxY = Math.max(margin, stageRect.height - h - margin);

  let prefX = anchor.x + offset.x;
  if (prefX + w > stageRect.width - margin) prefX = anchor.x - w - Math.abs(offset.x);
  let prefY = anchor.y + offset.y;
  if (prefY + h > stageRect.height - margin) {
    const aboveY = anchor.y - h - Math.abs(offset.y);
    prefY = aboveY >= margin ? aboveY : maxY;
  }
  prefX = clampVal(prefX, margin, maxX);
  prefY = clampVal(prefY, margin, maxY);

  if (avoidRects.length === 0 || overlapArea(prefX, prefY, w, h, avoidRects, 6) === 0) {
    return { left: Math.round(prefX), top: Math.round(prefY) };
  }

  const gap = 8;
  const candidates: FloatingCardPoint[] = [
    { x: prefX, y: prefY },
    { x: anchor.x - w - Math.abs(offset.x), y: prefY },
    { x: anchor.x + Math.abs(offset.x), y: anchor.y - h - Math.abs(offset.y) },
    { x: anchor.x - w - Math.abs(offset.x), y: anchor.y - h - Math.abs(offset.y) },
  ];
  for (const r of avoidRects) {
    if (r.width <= 0 || r.height <= 0) continue;
    candidates.push(
      { x: r.x - w - gap, y: prefY },
      { x: r.x + r.width + gap, y: prefY },
      { x: prefX, y: r.y - h - gap },
      { x: prefX, y: r.y + r.height + gap },
      { x: r.x - w - gap, y: r.y - h - gap },
    );
  }

  let bestX = prefX, bestY = prefY;
  let bestOverlap = Number.POSITIVE_INFINITY, bestDistSq = Number.POSITIVE_INFINITY;
  for (const c of candidates) {
    const cx = clampVal(c.x, margin, maxX);
    const cy = clampVal(c.y, margin, maxY);
    const ov = overlapArea(cx, cy, w, h, avoidRects, 6);
    const distSq = (cx - prefX) ** 2 + (cy - prefY) ** 2;
    if (ov < bestOverlap - 1e-3 || (Math.abs(ov - bestOverlap) <= 1e-3 && distSq < bestDistSq)) {
      bestOverlap = ov; bestDistSq = distSq; bestX = cx; bestY = cy;
    }
  }
  return { left: Math.round(bestX), top: Math.round(bestY) };
}

/** Projects a graph node's world position onto stage screen pixels matching `DaoCameraController.worldToScreen` (`T-034`). */
export function projectNodeScreenAnchor(
  payload: Pick<GraphScenePayload, "denseByRaw" | "posX" | "posY"> | null,
  rawId: number | null,
  camera: DaoCameraState | null,
): FloatingCardPoint | null {
  if (payload === null || rawId === null || camera === null) return null;
  const dense = payload.denseByRaw.get(rawId);
  if (dense === undefined) return null;
  const wx = payload.posX[dense];
  const wy = payload.posY[dense];
  if (wx === undefined || wy === undefined) return null;
  return {
    x: (wx - camera.centerX) * camera.scale + camera.viewportWidth * 0.5,
    y: (wy - camera.centerY) * camera.scale + camera.viewportHeight * 0.5,
  };
}

/** Finds the homeland focus point (start node or area centroid) for a Build Seed element (`T-034`). */
export function findElementSeedFocusPoint(
  payload: Pick<GraphScenePayload, "nodeCount" | "kindCodes" | "areas" | "posX" | "posY"> | null,
  elem: string,
): { readonly x: number; readonly y: number } | null {
  if (payload === null || payload.nodeCount <= 0) return null;
  const clean = elem.trim().toLowerCase();
  const targetArea = clean === "hon_don" || clean === "chaos" ? "chaos" : `el:${clean}`;
  let sumX = 0;
  let sumY = 0;
  let count = 0;
  for (let i = 0; i < payload.nodeCount; i += 1) {
    const area = (payload.areas[i] ?? "").toLowerCase();
    const matches = targetArea === "chaos" ? area === "chaos" : area === targetArea || area.includes(clean);
    if (!matches) continue;
    const x = payload.posX[i] ?? 0;
    const y = payload.posY[i] ?? 0;
    if ((payload.kindCodes[i] ?? 0) === NODE_KIND_START && (area === targetArea || (targetArea === "chaos" && area === "chaos"))) {
      return { x, y };
    }
    sumX += x;
    sumY += y;
    count += 1;
  }
  return count > 0 ? { x: sumX / count, y: sumY / count } : null;
}
