/**
 * Pure search/filter helpers (`TextNorm.fold()`) and `TooltipView` builders
 * for Dao Do nodes and 301-Way nodes. Zero React, zero Three.js, zero `#hex`.
 */

import type { DaoWayGraphNodeDto, TooltipView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { PSEUDO_LOCALE } from "../../../l10n/l10n.js";
import { getDefaultUiL10nStore, trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import {
  NODE_FLAG_GATED,
  NODE_FLAG_HAS_CAP,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_START,
  type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";
import {
  formatDaoKindLabel,
  formatPurityGrantLine,
  formatScaledModLine,
  formatStatTextLine,
  resolveDaoNodeTitle,
} from "./dao_card_format.js";

export type DaoKindFilter = "all" | "notable" | "keystone" | "mastery" | "capability";
export type DaoStatFamily = "all" | "offense" | "defense" | "sustain" | "cultivation" | "craft";

export interface DaoStatFamilyOption {
  readonly id: DaoStatFamily;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export const DAO_STAT_FAMILY_FILTERS: readonly DaoStatFamilyOption[] = [
  { id: "offense", en: "Offense", vi: "Công", zh: "攻伐" },
  { id: "defense", en: "Defense", vi: "Thủ", zh: "防御" },
  { id: "sustain", en: "Sustain", vi: "Hồi Phục", zh: "续航" },
  { id: "cultivation", en: "Cultivation", vi: "Tu Luyện", zh: "修炼" },
  { id: "craft", en: "Craft", vi: "Bách Nghệ", zh: "百艺" },
];

const STAT_FAMILY_MAP: Readonly<Record<string, Exclude<DaoStatFamily, "all">>> = {
  attack_pct: "offense", artifact_attack_pct: "offense", artifact_power_pct: "offense",
  crit_chance_pct: "offense", crit_damage_pct: "offense", accuracy_pct: "offense",
  pierce_pct: "offense", resist_pen_pct: "offense", x_soul: "offense", convert_pct: "offense",
  art_speed_pct: "offense", basic_speed_pct: "offense", companion_power_pct: "offense",
  companion_speed_pct: "offense", talisman_power_pct: "offense", formation_power_pct: "offense",
  stack_effect_pct: "offense", stack_grant: "offense", stack_duration_pct: "offense",
  curse_effect_pct: "offense", status_duration_pct: "offense",
  defense_pct: "defense", artifact_defense_pct: "defense", block_rating: "defense",
  evade_pct: "defense", ward_efficiency_pct: "defense", ward_bill_pct: "defense",
  cast_ward_duration_pct: "defense", body_shield_pct: "defense", resist_pct: "defense",
  soul_res_pct: "defense", status_resist_pct: "defense", timer_resist_pct: "defense",
  recharge_delay_pct: "defense", escape_pct: "defense",
  khi_huyet_pct: "sustain", health_regen_pct: "sustain", health_regen_inc_pct: "sustain",
  leech_health_pct: "sustain", healing_pct: "sustain", healing_taken_pct: "sustain",
  linh_luc_pct: "sustain", linh_luc_regen_pct: "sustain", linh_luc_regen_inc_pct: "sustain",
  linh_luc_on_hit_pct: "sustain", linh_luc_on_crit_pct: "sustain", leech_linh_luc_pct: "sustain",
  art_cost_pct: "sustain", art_cost_health_pct: "sustain", reserve_eff_pct: "sustain",
  companion_health_pct: "sustain",
  cultivation_speed_pct: "cultivation", cultivation_speed_per_element_pct: "cultivation",
  breakthrough_chance: "cultivation", safe_failure: "cultivation", density_bonus: "cultivation",
  lifespan_pct: "cultivation", lifespan_years: "cultivation", dan_doc_resist_pct: "cultivation",
  dan_doc_decay: "cultivation", dan_doc_no_penalty: "cultivation", tam_ma_resist_pct: "cultivation",
  qi_deviation_pct: "cultivation", pill_effect_pct: "cultivation", ngo_tinh: "cultivation",
  can_cot: "cultivation", than_hon: "cultivation", khi_van: "cultivation", dao_tam: "cultivation",
  mi_luc: "cultivation", than_thuc_pct: "cultivation", than_thuc_cost_pct: "cultivation",
  element_affinity_pct: "cultivation", co_duyen_pct: "cultivation",
  alchemy_success: "craft", alchemy_yield: "craft", pill_quality_chance: "craft",
  herb_growth_pct: "craft", field_plots: "craft", refining_success: "craft",
  refining_furnace: "craft", refine_grade_chance: "craft", talisman_success: "craft",
  talisman_altar: "craft", talisman_ink_pct: "craft", talisman_keep_pct: "craft",
  talisman_stock: "craft", taming_chance: "craft", beast_slots: "craft",
  swarm_control_pct: "craft", mission_income_pct: "craft", travel_speed_pct: "craft",
  stealth: "craft", artifact_slots: "craft", single_artifact: "craft",
  bonus_slots: "craft", free_slots: "craft", formation_upkeep_pct: "craft",
};

/** Classifies a Dao Do stat key into its player-facing stat family filter bucket (`T-034`). */
export function classifyDaoStatFamily(statKey: string): Exclude<DaoStatFamily, "all"> | null {
  const k = statKey.trim().toLowerCase();
  const direct = STAT_FAMILY_MAP[k];
  if (direct !== undefined) return direct;
  if (k.includes("attack") || k.includes("crit") || k.includes("pierce") || k.includes("pen") || k.includes("damage")) return "offense";
  if (k.includes("def") || k.includes("ward") || k.includes("shield") || k.includes("block") || k.includes("evade") || k.includes("resist")) return "defense";
  if (k.includes("health") || k.includes("khi_huyet") || k.includes("linh_luc") || k.includes("heal") || k.includes("regen") || k.includes("leech")) return "sustain";
  if (k.includes("cultivat") || k.includes("breakthrough") || k.includes("lifespan") || k.includes("dan_doc") || k.includes("tam_ma")) return "cultivation";
  if (k.includes("alchem") || k.includes("refin") || k.includes("talisman") || k.includes("herb") || k.includes("taming") || k.includes("mission")) return "craft";
  return null;
}

interface DaoElementFilter { readonly id: string; readonly label: string }

function activeUiLocale(): SupportedUiLocale {
  const raw = getDefaultUiL10nStore()?.activeLocale();
  return raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
}

/** `label` is read on every render, so it follows the active locale without the toolbar passing one. */
const elementFilter = (id: string, en: string, vi: string, zh: string): DaoElementFilter => ({
  id,
  get label() { return trUiText(activeUiLocale(), en, vi, zh); },
});

export const DAO_ELEMENT_FILTERS: readonly DaoElementFilter[] = [
  elementFilter("all", "All lands", "Mọi vùng", "全部地域"),
  elementFilter("hoa", "Fire (Hỏa)", "Hỏa", "火"),
  elementFilter("tho", "Earth (Thổ)", "Thổ", "土"),
  elementFilter("kim", "Metal (Kim)", "Kim", "金"),
  elementFilter("thuy", "Water (Thủy)", "Thủy", "水"),
  elementFilter("moc", "Wood (Mộc)", "Mộc", "木"),
  elementFilter("quang", "Light (Quang)", "Quang", "光"),
  elementFilter("am", "Dark (Ám)", "Ám", "暗"),
  elementFilter("loi", "Thunder (Lôi)", "Lôi", "雷"),
  elementFilter("phong", "Wind (Phong)", "Phong", "风"),
  elementFilter("chaos", "Chaos (Hỗn Độn)", "Hỗn Độn", "混沌"),
];

/** Every `category` of `dao.json`, plus the two placeholders used when a Way has none. */
const WAY_CATEGORY_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  arms: ["Arms", "Binh Khí", "兵器"],
  arts: ["Arts", "Chiêu Thức", "技法"],
  companion: ["Companion", "Đồng Hành", "同伴"],
  craft: ["Craft", "Bách Nghệ", "百艺"],
  defense: ["Defense", "Phòng Ngự", "防御"],
  element: ["Element", "Ngũ Hành", "五行"],
  heaven: ["Heaven", "Thiên Đạo", "天道"],
  life: ["Life", "Sinh Mệnh", "生命"],
  rules: ["Rules", "Quy Tắc", "法则"],
  soul: ["Soul", "Thần Hồn", "神魂"],
  other: ["Other", "Khác", "其他"],
  way: ["Way", "Đại Đạo", "大道"],
};

const SIDE_TREE_KIND_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  technique: ["Technique", "Công Pháp", "功法"],
  item: ["Artifact", "Pháp Bảo", "法宝"],
};

function formatSlugLabel(
  labels: Readonly<Record<string, readonly [string, string, string]>>,
  slug: string,
  locale: SupportedUiLocale,
): string {
  const clean = slug.trim().toLowerCase();
  const hit = labels[clean];
  return hit !== undefined ? trUiText(locale, hit[0], hit[1], hit[2]) : humanizeSlug(clean);
}

/** Localizes a Way `category` slug (`arms`, `heaven`, ...). */
export function formatWayCategory(category: string, locale: SupportedUiLocale = "en"): string {
  return formatSlugLabel(WAY_CATEGORY_LABELS, category, locale);
}

/** Localizes a side-tree `kind` slug (`technique`, `item`). */
export function formatSideTreeKind(kind: string, locale: SupportedUiLocale = "en"): string {
  return formatSlugLabel(SIDE_TREE_KIND_LABELS, kind, locale);
}

/** Exact v1 `dao_do_screen.gd:99-145` stat search aliases (EN/VI/ZH). */
const SEARCH_STAT_ALIASES: Readonly<Record<string, string>> = {
  khi_huyet_pct: "health hp vitality sinh luc mau 生命 气血",
  health_regen_pct: "health hp regen vitality hoi phuc mau 生命 回复",
  health_regen_inc_pct: "health hp regen vitality hoi phuc mau 生命 回复",
  leech_health_pct: "health hp leech lifesteal hut mau 吸血 生命",
  art_cost_health_pct: "health hp cost vitality 生命",
  companion_health_pct: "health hp companion vitality pet thu 生命 灵兽",
  linh_luc_pct: "qi mana spiritual power linh khi 灵力 真气",
  linh_luc_regen_pct: "qi mana regen linh khi hoi phuc 灵力 回复",
  linh_luc_regen_inc_pct: "qi mana regen linh khi hoi phuc 灵力 回复",
  linh_luc_on_hit_pct: "qi mana on hit linh khi 灵力",
  linh_luc_on_crit_pct: "qi mana on crit linh khi 灵力",
  leech_linh_luc_pct: "qi mana leech hut linh luc 灵力",
  density_bonus: "qi density linh khi 灵气",
  qi_deviation_pct: "qi deviation tau hoa nhap ma 走火入魔",
  attack_pct: "attack damage sat thuong tan cong cong kich 攻击 伤害",
  artifact_attack_pct: "attack damage artifact weapon phap bao sat thuong 攻击 法宝",
  defense_pct: "defense defence armor armour phong thu phong ngu 防御 护甲",
  artifact_defense_pct: "defense defence artifact phap bao phong thu 防御 法宝",
  crit_chance_pct: "crit critical bao kich chi mang 暴击",
  crit_damage_pct: "crit critical damage bao kich sat thuong chi mang 暴击 伤害",
  evade_pct: "evade dodge ne tranh 闪避",
  dan_doc_resist_pct: "pill toxicity dan doc khang doc 丹毒",
  dan_doc_decay: "pill toxicity dan doc decay 丹毒",
  dan_doc_no_penalty: "pill toxicity dan doc 丹毒",
  tam_ma_resist_pct: "heart demon tam ma khang tam ma 心魔",
  than_thuc_pct: "divine sense spirit sense than thuc 神识",
  than_thuc_cost_pct: "divine sense than thuc 神识",
  lifespan_pct: "lifespan longevity tho nguyen 寿元",
  lifespan_years: "lifespan longevity tho nguyen 寿元",
  breakthrough_chance: "breakthrough dot pha 突破",
  cultivation_speed_pct: "cultivation speed tu luyen 修炼",
  healing_pct: "heal healing hoi phuc tri lieu 治疗",
  healing_taken_pct: "heal healing hoi phuc tri lieu 治疗",
  ward_efficiency_pct: "ward shield ho thuat 护盾",
  body_shield_pct: "shield body ho the 护盾",
  block_rating: "block parry do don 格挡",
  resist_pen_pct: "penetration pen xuyen khang 穿透",
  pierce_pct: "pierce penetration xuyen giap 穿透",
  x_soul: "soul damage than hon sat thuong 神魂 伤害",
  soul_res_pct: "soul resist than hon khang 神魂",
  convert_pct: "damage conversion chuyen hoa 转化",
};

export function computeFilteredMatches(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  foldedQuery: string,
  kindFilter: DaoKindFilter,
  elementFilter: string,
  statFamilyFilter: DaoStatFamily = "all",
): { readonly matchIds: Set<number> | null; readonly orderedMatches: number[] } {
  const hasQuery = foldedQuery.trim().length > 0;
  const hasKind = kindFilter !== "all";
  const hasElem = elementFilter !== "all";
  const hasStatFamily = statFamilyFilter !== "all";
  if (!hasQuery && !hasKind && !hasElem && !hasStatFamily) {
    return { matchIds: null, orderedMatches: [] };
  }

  const q = foldedQuery.trim();
  const matches = new Set<number>();
  const ordered: number[] = [];

  for (let i = 0; i < payload.nodeCount; i += 1) {
    const rawId = payload.rawIds[i] ?? -1;
    const kc = payload.kindCodes[i] ?? 0;
    const flags = payload.flags[i] ?? 0;
    const cid = payload.clusterIds[i] ?? 0;
    const area = payload.areas[i] ?? "";

    if (kindFilter === "notable" && kc !== NODE_KIND_NOTABLE) continue;
    if (kindFilter === "keystone" && kc !== NODE_KIND_KEYSTONE) continue;
    if (kindFilter === "mastery" && (kc !== NODE_KIND_NOTABLE || cid <= 0)) continue;
    if (kindFilter === "capability" && (flags & NODE_FLAG_HAS_CAP) === 0) continue;

    if (hasElem) {
      if (elementFilter === "chaos") {
        if (area !== "chaos" && (flags & NODE_FLAG_GATED) === 0) continue;
      } else if (!area.includes(elementFilter)) {
        continue;
      }
    }

    const meta = payload.mode === "main" ? catalogs.nodeMetaById.get(rawId) : undefined;
    if (hasStatFamily) {
      const statKeys =
        meta !== undefined && meta.statKeys.length > 0
          ? meta.statKeys
          : payload.primaryStats?.[i]
            ? [payload.primaryStats[i]!]
            : [];
      if (!statKeys.some((sk) => classifyDaoStatFamily(sk) === statFamilyFilter)) continue;
    }

    if (hasQuery) {
      const name = payload.names[i] ?? "";
      const aliasText = meta?.statKeys
        .map((sk) => SEARCH_STAT_ALIASES[sk] ?? "")
        .filter((s) => s.length > 0)
        .join(" ") ?? "";
      const haystack = fold(
        `${name} ${rawId} ${area} ${meta?.desc ?? ""} ${meta?.effect ?? ""} ${aliasText}`,
      );
      if (!haystack.includes(q)) continue;
    }

    matches.add(rawId);
    ordered.push(rawId);
  }

  return { matchIds: matches, orderedMatches: ordered };
}

function kindCodeToStr(kc: number): string {
  switch (kc) {
    case NODE_KIND_START:
      return "start";
    case NODE_KIND_KEYSTONE:
      return "keystone";
    case NODE_KIND_NOTABLE:
      return "notable";
    case NODE_KIND_ROAD:
      return "road";
    default:
      return "small";
  }
}

const DAO_STAT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  khi_huyet_pct: ["Max Health %", "Khí Huyết %", "气血上限%"],
  health_regen_pct: ["Health Regen /s %", "Hồi Khí Huyết /s %", "每秒气血回复%"],
  health_regen_inc_pct: ["Increased Health Regen %", "Tăng Hồi Khí Huyết %", "气血回复提升%"],
  leech_health_pct: ["Health Leech %", "Hút Khí Huyết %", "气血吸取%"],
  linh_luc_pct: ["Max Qi %", "Linh Lực %", "灵力上限%"],
  linh_luc_regen_pct: ["Qi Regen /s %", "Hồi Linh Lực /s %", "每秒灵力回复%"],
  linh_luc_regen_inc_pct: ["Increased Qi Regen %", "Tăng Hồi Linh Lực %", "灵力回复提升%"],
  than_thuc_pct: ["Divine Sense %", "Thần Thức %", "神识%"],
  attack_pct: ["Attack %", "Công Kích %", "攻击%"],
  artifact_attack_pct: ["Artifact Attack %", "Công Kích Pháp Bảo %", "法宝攻击%"],
  defense_pct: ["Defense %", "Phòng Ngự %", "防御%"],
  artifact_defense_pct: ["Artifact Defense %", "Phòng Ngự Pháp Bảo %", "法宝防御%"],
  crit_chance_pct: ["Crit Chance %", "Bạo Kích %", "暴击率%"],
  crit_damage_pct: ["Crit Damage %", "Sát Thương Bạo %", "暴击伤害%"],
  evade_pct: ["Evasion %", "Né Tránh %", "闪避%"],
  cultivation_speed_pct: ["Cultivation Speed %", "Tốc Độ Tu Luyện %", "修炼速度%"],
  healing_pct: ["Healing %", "Hồi Phục %", "治疗%"],
  ward_efficiency_pct: ["Ward Efficiency %", "Hiệu Suất Hộ Thuẫn %", "护盾效率%"],
  body_shield_pct: ["Body Shield %", "Hộ Thể %", "护体%"],
  block_rating: ["Block Rating", "Chặn Đòn", "格挡"],
  resist_pen_pct: ["Resist Penetration %", "Xuyên Kháng %", "抗性穿透%"],
  pierce_pct: ["Armor Pierce %", "Xuyên Giáp %", "破甲%"],
  dan_doc_resist_pct: ["Pill Toxicity Resist %", "Kháng Đan Độc %", "丹毒抗性%"],
  tam_ma_resist_pct: ["Heart Demon Resist %", "Kháng Tâm Ma %", "心魔抗性%"],
  lifespan_pct: ["Lifespan %", "Thọ Nguyên %", "寿元%"],
  breakthrough_chance: ["Breakthrough Odds", "Tỷ Lệ Đột Phá", "突破几率"],
  qi_deviation_pct: ["Qi Deviation %", "Tẩu Hỏa %", "走火入魔%"],
  dao_tam: ["Dao Heart", "Đạo Tâm", "道心"],
  ngo_tinh: ["Comprehension", "Ngộ Tính", "悟性"],
};

const DAO_AREA_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  tho: ["Earth", "Thổ", "土"],
  kim: ["Metal", "Kim", "金"],
  thuy: ["Water", "Thủy", "水"],
  moc: ["Wood", "Mộc", "木"],
  hoa: ["Fire", "Hỏa", "火"],
  bang: ["Ice", "Băng", "冰"],
  loi: ["Thunder", "Lôi", "雷"],
  phong: ["Wind", "Phong", "风"],
  quang: ["Light", "Quang", "光"],
  am: ["Dark", "Ám", "暗"],
  chaos: ["Chaos", "Hỗn Độn", "混沌"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"],
  exact: ["Dao Domain", "Đạo Vực", "道域"],
  outer: ["Outer Rim", "Ngoại Vực", "外域"],
  rim: ["Outer Rim", "Ngoại Vực", "外域"],
  inner: ["Inner Core", "Nội Vực", "内域"],
  core: ["Inner Core", "Nội Vực", "内域"],
};

/** Localizes internal Dao Do area slugs (`el:tho`, `border:kim:thuy`, `chaos`, `exact`, etc.). */
export function formatDaoAreaSlug(rawArea: string, locale: SupportedUiLocale = "en"): string {
  const clean = rawArea.trim().toLowerCase();
  if (clean.length === 0) return trUiText(locale, "Dao Domain", "Đạo Vực", "道域");
  const stripped = clean.replace(/^(?:el|var|border|pair|ring|road|land|zone):/, "");
  const direct = DAO_AREA_LABELS[stripped];
  if (direct !== undefined) return trUiText(locale, direct[0], direct[1], direct[2]);
  if (stripped.includes(":") || stripped.includes("/") || stripped.includes("-")) {
    const parts = stripped
      .split(/[:/-]+/)
      .filter((p) => p.length > 0)
      .map((p) => {
        const hit = DAO_AREA_LABELS[p];
        return hit !== undefined ? trUiText(locale, hit[0], hit[1], hit[2]) : humanizeSlug(p);
      });
    if (parts.length > 0) return parts.join(" / ");
  }
  return humanizeSlug(stripped);
}

/** Localizes a raw Dao Do stat slug for EN/VI/ZH tooltips (`RC8B-P2-02`). */
export function formatDaoStatKey(statKey: string, locale: SupportedUiLocale = "en"): string {
  const clean = statKey.trim().toLowerCase();
  const entry = DAO_STAT_LABELS[clean];
  if (entry !== undefined) return trUiText(locale, entry[0], entry[1], entry[2]);
  if (clean.endsWith("_pct")) {
    return `${humanizeSlug(clean.slice(0, -4))} %`;
  }
  return humanizeSlug(clean);
}

function formatNodeModsLine(
  meta: DaoUiCatalogs["nodeMetaById"] extends Map<number, infer V> ? V : never,
  locale: SupportedUiLocale,
): string {
  const parts: string[] = [];
  if (meta.mods !== undefined && meta.mods.length > 0) {
    for (const m of meta.mods) {
      parts.push(formatScaledModLine(m, locale));
    }
  } else if (meta.desc) {
    parts.push(
      meta.desc.replace(/\b([a-z][a-z0-9_]*):/g, (_m, k: string) => `${formatDaoStatKey(k, locale)}:`),
    );
  }
  if (meta.grants !== undefined) {
    for (const [el, amt] of Object.entries(meta.grants)) {
      parts.push(formatPurityGrantLine(el, amt, locale));
    }
  }
  return parts.join(" · ");
}

export function buildDaoNodeTooltip(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  rawId: number,
  isOpen: boolean,
  isPlanned: boolean,
  routeCost: number,
  locale: SupportedUiLocale = "en",
  chaosGateOpen = false,
): TooltipView | null {
  const dense = payload.denseByRaw.get(rawId);
  if (dense === undefined) return null;
  const kc = payload.kindCodes[dense] ?? 0;
  const kindStr = kindCodeToStr(kc);
  const name = resolveDaoNodeTitle(payload.names[dense], kindStr, locale);
  const area = payload.areas[dense] ?? "exact";
  const areaLabel = formatDaoAreaSlug(area, locale);
  const flags = payload.flags[dense] ?? 0;
  const meta = catalogs.nodeMetaById.get(rawId);

  const lines: string[] = [];
  if (meta !== undefined) {
    const modsLine = formatNodeModsLine(meta, locale);
    if (modsLine.length > 0) lines.push(modsLine);
  }
  if (meta?.effect) {
    lines.push(`${trUiText(locale, "Effect:", "Hiệu ứng:", "效果：")} [[${meta.effect}|${humanizeSlug(meta.effect)}]]`);
  }
  if (meta?.closes) {
    lines.push(`${trUiText(locale, "Trade-off:", "Đánh đổi:", "代价：")} ${meta.closes}`);
  }
  if (meta?.cap !== null && meta?.cap !== undefined) {
    const capInfo = catalogs.capabilitiesById.get(meta.cap);
    lines.push(`${trUiText(locale, "Capability:", "Năng lực:", "能力：")} ${capInfo?.name ?? `#${meta.cap}`}`);
  }
  if ((flags & NODE_FLAG_GATED) !== 0 && !chaosGateOpen) {
    lines.push(
      trUiText(
        locale,
        "Chaos-gated: requires [[hon_don|Hỗn Độn]] or all 5 roots pure.",
        "Khóa Hỗn Độn: cần [[hon_don|Hỗn Độn]] hoặc ngũ hành linh căn thuần khiết.",
        "混沌门槛：需要 [[hon_don|混沌]] 或五行灵根俱全。",
      ),
    );
  }
  if (lines.length === 0) {
    const statusNote = isOpen
      ? trUiText(locale, "Allocated", "Đã mở", "已点亮")
      : isPlanned
        ? trUiText(locale, "In the plan", "Đang trong kế hoạch", "已加入规划")
        : routeCost > 0
          ? trUiText(locale, `${routeCost} step(s) in ${areaLabel}.`, `${routeCost} bước tại ${areaLabel}.`, `位于 ${areaLabel}（${routeCost} 步）。`)
          : trUiText(locale, `No stats (${areaLabel}).`, `Không có chỉ số (${areaLabel}).`, `无属性加成（${areaLabel}）。`);
    lines.push(statusNote);
  }

  return {
    key: `dao_node:${rawId}`,
    title: name,
    subtitle: `${formatDaoKindLabel(kindStr, locale)} · ${areaLabel}`,
    body_markup: lines.join(" "),
    breakdown: null,
    wiki_slug: `dao_do/node_${rawId}`,
  };
}

export function buildWayNodeTooltip(
  wayName: string,
  node: DaoWayGraphNodeDto,
  locale: SupportedUiLocale = "en",
): TooltipView {
  const modsList =
    node.mods !== null && node.mods !== undefined && node.mods.length > 0
      ? node.mods.map((m) => formatScaledModLine(m, locale))
      : node.mod_summaries.map((line) => formatStatTextLine(line, locale));
  const mods =
    modsList.length > 0
      ? modsList.join(" · ")
      : trUiText(locale, "No stats", "Không có chỉ số", "无属性加成");
  const wayKind = formatDaoKindLabel(node.kind, locale);
  const title = resolveDaoNodeTitle(node.label, node.kind, locale);
  const facet = (node.facet ?? "").trim();
  const subtitle = facet.length > 0 ? `${wayKind} · ${facet}` : `${wayName} · ${wayKind}`;
  return {
    key: `way_node:${node.id}`,
    title,
    subtitle,
    body_markup:
      node.effect !== null
        ? `${mods} · ${trUiText(locale, "Effect:", "Hiệu ứng:", "效果：")} ${node.effect}`
        : mods,
    breakdown: null,
    wiki_slug: `dao_way/${node.id}`,
  };
}
