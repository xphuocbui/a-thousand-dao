/**
 * Left column of `CharacterEquipmentTab`: real `Đạo Đồ` card (open marks, unspent points,
 * notable/phantom preflight pills) and live `Crafts` card (`Khí Đạo`, `Đan Đạo`, `Phù Đạo`,
 * `Trận Đạo`, `Linh Thực` with levels, XP, blueprint/recipe/pattern counts, and RS/RGC tooltips).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import type {
  AbodeDetailView,
  CharacterView,
  DaoDoView,
  RefiningDetailView,
  TalismanDetailView,
} from "@ttd/bridge-types";
import { formatNum, navigateToWindow, useWindowQuery, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { findStatTotal, iconSocketStyle, trChar } from "./character_helpers.js";
import { CHAR_INSET_STYLE, CHAR_SUBHEAD_STYLE, CHAR_TILE_STYLE } from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export interface CharacterEquipmentDaoCraftsProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
}

/** Real `Đạo Đồ` + `Crafts` cards for `CharacterEquipmentTab`. */
export function CharacterEquipmentDaoCrafts({ data, lang }: CharacterEquipmentDaoCraftsProps) {
  const daoQuery = useWindowQuery<DaoDoView & { readonly kind: "dao_do_state" }>(
    `equip_daodo:${data.person_id}`,
    { kind: "dao_do_state", person_id: data.person_id },
    true,
  );
  const refiningQuery = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    `equip_refining:${data.person_id}`,
    { kind: "refining_detail" },
    data.is_player,
  );
  const talismanQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    `equip_talismans:${data.person_id}`,
    { kind: "talisman_detail" },
    data.is_player,
  );
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    `equip_abode:${data.person_id}`,
    { kind: "abode_detail" },
    data.is_player,
  );

  const daoOpen = daoQuery.data?.budget.open ?? Math.max(0, Math.round(findStatTotal(data, "dao_marks_open") ?? 0));
  const daoUnspent = daoQuery.data?.budget.unspent ?? Math.max(0, Math.round(findStatTotal(data, "dao_points_unspent") ?? 0));
  const daoTotal = daoQuery.data?.budget.total ?? daoOpen + daoUnspent;

  const notableMatches = (data.preflight?.scoped_matches ?? []).filter((m) => m.source_id.startsWith("tree:"));
  const hasPhantomCompanions = (data.preflight?.phantom_companion_sources.length ?? 0) > 0;

  const khiDaoLv = Math.max(0, Math.round(data.khi_dao_level ?? findStatTotal(data, "khi_dao_level") ?? findStatTotal(data, "refining_level") ?? 0));
  const khiDaoXp = Math.max(0, Math.round(findStatTotal(data, "khi_dao_xp") ?? 0));
  const khiDaoRs = findStatTotal(data, "refining_rs") ?? findStatTotal(data, "rs_total") ?? 0;
  const khiDaoRgc = findStatTotal(data, "refining_rgc") ?? findStatTotal(data, "rgc") ?? 0;
  const blueprintCnt = refiningQuery.data?.known_blueprint_count ?? 0;
  const alchemyRecipes = (refiningQuery.data?.recipes ?? []).filter(
    (r) => r.category.toLowerCase().includes("alchemy") || r.category.toLowerCase().includes("pill"),
  ).length;
  const danDaoLv = Math.max(0, Math.round(data.dan_dao_level ?? findStatTotal(data, "dan_dao_level") ?? findStatTotal(data, "alchemy_level") ?? 0));
  const phuDaoLv = Math.max(0, Math.round(data.phu_dao_level ?? findStatTotal(data, "phu_dao_level") ?? findStatTotal(data, "talisman_level") ?? 0));
  const patternCnt = talismanQuery.data?.patterns.length ?? 0;
  const tranDaoLv = Math.max(0, Math.round(data.tran_dao_level ?? findStatTotal(data, "tran_dao_level") ?? findStatTotal(data, "formation_level") ?? 0));
  const linhThucLv = Math.max(0, Math.round(data.linh_thuc_level ?? findStatTotal(data, "linh_thuc_level") ?? findStatTotal(data, "herbology_level") ?? 0));
  const knownHerbs = abodeQuery.data?.known_herbs.length ?? 0;

  const craftRows = [
    {
      id: "artifacts",
      en: "Way of Artifacts (Khí Đạo)",
      vi: "Khí Đạo (Luyện Khí)",
      zh: "器道（炼器）",
      statText: `Lv ${khiDaoLv}/9 · ${blueprintCnt} ${trChar(lang, "BPs", "đồ phổ", "图谱")}`,
      tipSummary: trChar(
        lang,
        `Khí Đạo Lv ${khiDaoLv}/9 (XP ${khiDaoXp}) · RS ${khiDaoRs >= 0 ? "+" : ""}${formatNum(khiDaoRs, 1)} · RGC ${khiDaoRgc >= 0 ? "+" : ""}${formatNum(khiDaoRgc, 2)}`,
        `Khí Đạo cấp ${khiDaoLv}/9 (KN ${khiDaoXp}) · RS ${khiDaoRs >= 0 ? "+" : ""}${formatNum(khiDaoRs, 1)} · RGC ${khiDaoRgc >= 0 ? "+" : ""}${formatNum(khiDaoRgc, 2)}`,
        `器道 ${khiDaoLv}/9 级（经验 ${khiDaoXp}）· RS ${khiDaoRs >= 0 ? "+" : ""}${formatNum(khiDaoRs, 1)} · RGC ${khiDaoRgc >= 0 ? "+" : ""}${formatNum(khiDaoRgc, 2)}`,
      ),
      target: "refining",
      section: "recipes",
      icon: "/assets/icons/symbols/sym_forge.png",
    },
    {
      id: "alchemy",
      en: "Way of Alchemy (Đan Đạo)",
      vi: "Đan Đạo (Luyện Đan)",
      zh: "丹道（炼丹）",
      statText: `Lv ${danDaoLv}/9 · ${alchemyRecipes} ${trChar(lang, "recipes", "đan phương", "丹方")}`,
      tipSummary: trChar(
        lang,
        `Đan Đạo Lv ${danDaoLv}/9 · ${alchemyRecipes} known pill recipes.`,
        `Đan Đạo cấp ${danDaoLv}/9 · ${alchemyRecipes} đan phương đã biết.`,
        `丹道 ${danDaoLv}/9 级 · 已掌握 ${alchemyRecipes} 张丹方。`,
      ),
      target: "refining",
      section: "alchemy",
      icon: "/assets/icons/symbols/sym_alchemy.png",
    },
    {
      id: "talismans",
      en: "Way of Talismans (Phù Đạo)",
      vi: "Phù Đạo (Chế Phù)",
      zh: "符道（制符）",
      statText: `Lv ${phuDaoLv}/9 · ${patternCnt} ${trChar(lang, "patterns", "phù văn", "符文")}`,
      tipSummary: trChar(
        lang,
        `Phù Đạo Lv ${phuDaoLv}/9 · ${patternCnt} known talisman patterns.`,
        `Phù Đạo cấp ${phuDaoLv}/9 · ${patternCnt} phù văn đã biết.`,
        `符道 ${phuDaoLv}/9 级 · 已掌握 ${patternCnt} 道符箓图样。`,
      ),
      target: "talismans",
      section: "draw",
      icon: "/assets/icons/symbols/sym_talisman.png",
    },
    {
      id: "formations",
      en: "Way of Formations (Trận Đạo)",
      vi: "Trận Đạo (Trận Pháp)",
      zh: "阵道（阵法）",
      statText: `Lv ${tranDaoLv}/9 · ${data.formation.diagram_name}`,
      tipSummary: trChar(
        lang,
        `Trận Đạo Lv ${tranDaoLv}/9 · Active diagram: ${data.formation.diagram_name}.`,
        `Trận Đạo cấp ${tranDaoLv}/9 · Trận đồ hiện tại: ${data.formation.diagram_name}.`,
        `阵道 ${tranDaoLv}/9 级 · 当前阵图：${data.formation.diagram_name}。`,
      ),
      target: "fight",
      section: "formation",
      icon: "/assets/icons/symbols/sym_formation.png",
    },
    {
      id: "herbology",
      en: "Way of Herbology (Linh Thực)",
      vi: "Linh Thực (Linh Dược)",
      zh: "灵植（药理）",
      statText: `Lv ${linhThucLv}/9 · ${knownHerbs} ${trChar(lang, "herbs", "linh thảo", "灵草")}`,
      tipSummary: trChar(
        lang,
        `Linh Thực Lv ${linhThucLv}/9 · ${knownHerbs} known spirit herb varieties.`,
        `Linh Thực cấp ${linhThucLv}/9 · ${knownHerbs} giống linh thảo đã biết.`,
        `灵植 ${linhThucLv}/9 级 · 已知 ${knownHerbs} 种灵草。`,
      ),
      target: "abode",
      section: "plots",
      icon: "/assets/icons/symbols/sym_herb.png",
    },
  ] as const;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
      <section style={CHAR_INSET_STYLE} data-testid="character-equipment-daodo-card">
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_dao_do.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
            {lang === "zh_CN" ? "道图" : "ĐẠO ĐỒ"}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, textTransform: "none" }}>
            {daoOpen} / {daoTotal}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
          <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 7px" }} data-testid="equip-daodo-open">
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>
              <img src="/assets/icons/symbols/sym_dao_mark.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trChar(lang, "Đạo Marks Open", "Ấn Ký Đã Mở", "已点亮道印")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>{daoOpen}</strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 7px" }} data-testid="equip-daodo-unspent">
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>
              <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {trChar(lang, "Points Unspent", "Điểm Chưa Dùng", "未分配点数")}
            </span>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: daoUnspent > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
              {daoUnspent}
            </strong>
          </div>
        </div>

        {(notableMatches.length > 0 || hasPhantomCompanions) && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} data-testid="equip-daodo-preflight-pills">
            {notableMatches.slice(0, 5).map((nm) => {
              const ok = !nm.inactive && nm.matched_art_count > 0;
              return (
                <span
                  key={nm.source_id}
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 4,
                    padding: "2px 6px",
                    borderRadius: 3,
                    border: `1px solid ${ok ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)"}`,
                    backgroundColor: ok ? "var(--ttd-danger-low-bg)" : "var(--ttd-danger-high-bg)",
                    color: ok ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 600,
                  }}
                >
                  <img src={ok ? "/assets/icons/ui/badge_verdict_yes.png" : "/assets/icons/ui/badge_verdict_no.png"} alt="" width={11} height={11} />
                  {nm.source_name} · {ok ? `${nm.matched_art_count} ${trChar(lang, "arts", "thuật", "术")}` : trChar(lang, "0 arts", "0 thuật", "0 术")}
                </span>
              );
            })}
            {hasPhantomCompanions && (
              <span
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 4,
                  padding: "2px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-delta-neg)",
                  backgroundColor: "var(--ttd-danger-high-bg)",
                  color: "var(--ttd-delta-neg)",
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 600,
                }}
              >
                <img src="/assets/icons/ui/badge_verdict_no.png" alt="" width={11} height={11} />
                {trChar(lang, "No bonded beast active", "Chưa có linh thú xuất chiến", "无出战灵兽")}
              </span>
            )}
          </div>
        )}

        <div style={{ display: "flex", justifyContent: "flex-start" }}>
          <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("dao_do", data.person_id)}>
            <img src="/assets/icons/ui/win_dao_do.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {trChar(lang, "Open Đạo Đồ", "Mở Đạo Đồ", "打开道图")}
          </button>
        </div>
      </section>

      <section style={CHAR_INSET_STYLE} data-testid="character-equipment-crafts-card">
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/symbols/sym_forge.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {trChar(lang, "CRAFTS", "BÁCH NGHỆ", "百艺")}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          {craftRows.map((cw) => (
            <div
              key={cw.id}
              tabIndex={0}
              data-testid={`equip-craft-row-${cw.id}`}
              {...createTooltipTriggerProps({
                entityKey: `ui:char:craft:${cw.id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:char:craft:${cw.id}`,
                  trChar(lang, cw.en, cw.vi, cw.zh),
                  cw.tipSummary,
                  cw.statText,
                ),
              })}
              style={{
                ...CHAR_TILE_STYLE,
                alignItems: "center",
                justifyContent: "space-between",
                padding: "4px 7px",
                fontSize: "var(--ttd-text-small)",
              }}
            >
              <span style={{ display: "inline-flex", alignItems: "center", gap: 6, minWidth: 0 }}>
                <span style={iconSocketStyle(22)}>
                  <img src={cw.icon} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                </span>
                <span style={{ display: "flex", flexDirection: "column", minWidth: 0 }}>
                  <span style={{ fontWeight: 600, fontSize: "var(--ttd-text-compact)" }}>{trChar(lang, cw.en, cw.vi, cw.zh)}</span>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                    {cw.statText}
                  </span>
                </span>
              </span>
              {data.is_player && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid={`btn-craft-way-${cw.id}`}
                  onClick={() => navigateToWindow(cw.target, data.person_id, cw.section)}
                >
                  {trChar(lang, "Open ›", "Mở ›", "前往 ›")}
                </button>
              )}
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
