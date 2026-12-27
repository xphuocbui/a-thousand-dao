/**
 * Pure search/filter helpers (`TextNorm.fold()`) and `TooltipView` builders
 * for Dao Do nodes and 301-Way nodes. Zero React, zero Three.js, zero `#hex`.
 */

import type { Breakdown, DaoWayGraphNodeDto, TooltipView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import {
  NODE_FLAG_GATED,
  NODE_FLAG_HAS_CAP,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_START,
  nodeKindCode,
  type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";

export type DaoKindFilter = "all" | "notable" | "keystone" | "mastery" | "capability";

export const DAO_ELEMENT_FILTERS: ReadonlyArray<{ readonly id: string; readonly label: string }> = [
  { id: "all", label: "All lands" },
  { id: "hoa", label: "Fire (Hỏa)" },
  { id: "tho", label: "Earth (Thổ)" },
  { id: "kim", label: "Metal (Kim)" },
  { id: "thuy", label: "Water (Thủy)" },
  { id: "moc", label: "Wood (Mộc)" },
  { id: "quang", label: "Light (Quang)" },
  { id: "am", label: "Dark (Ám)" },
  { id: "loi", label: "Thunder (Lôi)" },
  { id: "phong", label: "Wind (Phong)" },
  { id: "chaos", label: "Chaos (Hỗn Độn)" },
];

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
): { readonly matchIds: Set<number> | null; readonly orderedMatches: number[] } {
  const hasQuery = foldedQuery.trim().length > 0;
  const hasKind = kindFilter !== "all";
  const hasElem = elementFilter !== "all";
  if (!hasQuery && !hasKind && !hasElem) {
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

    if (hasQuery) {
      const name = payload.names[i] ?? "";
      const meta = payload.mode === "main" ? catalogs.nodeMetaById.get(rawId) : undefined;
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

function kindLabel(kc: number): string {
  switch (kc) {
    case NODE_KIND_START:
      return "Dao Source (Start)";
    case NODE_KIND_KEYSTONE:
      return "Keystone";
    case NODE_KIND_NOTABLE:
      return "Notable";
    case NODE_KIND_ROAD:
      return "Road";
    default:
      return "Minor Mark";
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
  if (meta.mods !== undefined && meta.mods.length > 0) {
    return meta.mods
      .map((m) => `${formatDaoStatKey(m.stat, locale)}: ${m.value >= 0 ? "+" : ""}${m.value}`)
      .join(" · ");
  }
  if (!meta.desc) return "";
  return meta.desc.replace(/\b([a-z][a-z0-9_]*):/g, (_m, k: string) => `${formatDaoStatKey(k, locale)}:`);
}

export function buildDaoNodeTooltip(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  rawId: number,
  isOpen: boolean,
  isPlanned: boolean,
  routeCost: number,
  locale: SupportedUiLocale = "en",
): TooltipView | null {
  const dense = payload.denseByRaw.get(rawId);
  if (dense === undefined) return null;
  const kc = payload.kindCodes[dense] ?? 0;
  const name = payload.names[dense] ?? `Node #${rawId}`;
  const area = payload.areas[dense] ?? "exact";
  const areaLabel = formatDaoAreaSlug(area, locale);
  const cid = payload.clusterIds[dense] ?? 0;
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
  if ((flags & NODE_FLAG_GATED) !== 0) {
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
    lines.push(trUiText(locale, `Node #${rawId} in ${areaLabel}.`, `Nút #${rawId} tại ${areaLabel}.`, `位于 ${areaLabel} 的节点 #${rawId}。`));
  }

  const breakdown: Breakdown = {
    label_key: "dao_do.allocation",
    total: isOpen ? 0 : routeCost,
    steps: [
      {
        label_key: "dao_do.status",
        value: isOpen ? 1 : isPlanned ? 2 : 0,
        pct: null,
        after: null,
        lo: null,
        hi: null,
        op: { kind: "set" },
        source_key: isOpen ? "open" : isPlanned ? "planned" : "unallocated",
        bound_kind: null,
        clamped_side: null,
      },
      {
        label_key: "dao_do.cluster",
        value: cid,
        pct: null,
        after: null,
        lo: null,
        hi: null,
        op: { kind: "set" },
        source_key: areaLabel,
        bound_kind: null,
        clamped_side: null,
      },
      {
        label_key: "dao_do.path_cost",
        value: isOpen ? 0 : routeCost,
        pct: null,
        after: isOpen ? 0 : routeCost,
        lo: null,
        hi: null,
        op: { kind: "add" },
        source_key: "shared_pool",
        bound_kind: null,
        clamped_side: null,
      },
    ],
  };

  return {
    key: `dao_node:${rawId}`,
    title: name,
    subtitle: `${kindLabel(kc)} · #${rawId} · ${areaLabel}`,
    body_markup: lines.join(" "),
    breakdown,
    wiki_slug: `dao_do/node_${rawId}`,
  };
}

export function buildWayNodeTooltip(
  wayName: string,
  node: DaoWayGraphNodeDto,
  locale: SupportedUiLocale = "en",
): TooltipView {
  const mods =
    node.mod_summaries.length > 0
      ? node.mod_summaries.join(" · ")
      : trUiText(locale, "Connector node", "Nút kết nối", "连接节点");
  const normalized = node.kind.trim().toLowerCase();
  const wayKind =
    normalized === "capstone"
      ? trUiText(locale, "Capstone", "Đỉnh Cao", "顶点")
      : normalized === "s" || normalized === "small"
        ? trUiText(locale, "Small", "Tiểu Nút", "小节点")
        : kindLabel(nodeKindCode(node.kind));
  const title =
    node.label && node.label.trim().length > 0
      ? node.label
      : node.mod_summaries[0]
        ? node.mod_summaries[0]
        : `${wayKind} #${node.id}`;
  return {
    key: `way_node:${node.id}`,
    title,
    subtitle: `${wayName} · #${node.id} · ${wayKind}`,
    body_markup:
      node.effect !== null
        ? `${mods} · ${trUiText(locale, "Effect:", "Hiệu ứng:", "效果：")} ${node.effect}`
        : mods,
    breakdown: {
      label_key: "dao_way.node",
      total: node.open ? 1 : 0,
      steps: [
        {
          label_key: "dao_way.status",
          value: node.open ? 1 : 0,
          pct: null,
          after: null,
          lo: null,
          hi: null,
          op: { kind: "set" },
          source_key: node.open ? "open" : "locked",
          bound_kind: null,
          clamped_side: null,
        },
      ],
    },
    wiki_slug: `dao_way/${node.id}`,
  };
}
