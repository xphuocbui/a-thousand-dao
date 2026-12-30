/**
 * Rich v1-faithful `WayHeader` plaque, `WayCapstonesTipBtn` + tooltip popover,
 * and `WayAdvisorStrip` extracted from `WayPanel.tsx` (`dao_do/way_graph_view.gd:174-420`).
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useState } from "react";
import type { DaoWayGraphView } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { L10nStore } from "../../../l10n/index.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { formatDaoStatName } from "./dao_card_format.js";
import type { WayExtraMeta } from "./dao_catalog_extras.js";
import type { WayCatalogEntry } from "./dao_data_client.js";
import { formatWayCategory } from "./dao_filters.js";

const WAY_SEAL_ICON = "/assets/icons/ui/seal_way_glimpsed.png";
const WAY_CATEGORY_EMBLEMS: Readonly<Record<string, string>> = {
  arms: "/assets/icons/ui/badge_combat_jian.png",
  arts: "/assets/icons/ui/medallion_battle_clash.png",
  companion: "/assets/icons/ui/win_beasts.png",
  craft: "/assets/icons/ui/bubble_work.png",
  defense: "/assets/icons/ui/status_shield.png",
  element: "/assets/icons/ui/badge_star_dao.png",
  heaven: "/assets/icons/ui/badge_cat_tribulation.png",
  life: "/assets/icons/hud/res_lifespan.png",
  rules: "/assets/icons/ui/win_dao_do.png",
  soul: "/assets/icons/ui/tp_than_hon.png",
};

export function resolveWayEmblem(category: string): string {
  return WAY_CATEGORY_EMBLEMS[category.trim().toLowerCase()] ?? WAY_SEAL_ICON;
}

export interface WayHeaderPlaqueProps {
  readonly activeWay: DaoWayGraphView;
  readonly catalogMeta: WayCatalogEntry | undefined;
  readonly extra: WayExtraMeta | undefined;
  readonly unlocked: boolean;
  readonly isAvatar: boolean;
  readonly plannedCount: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore;
}

/** Rich v1-style Way header plaque with 56px badge, gloss, quote, theme_stats, cap bar & capstone tip button. */
export function WayHeaderPlaque({
  activeWay,
  catalogMeta,
  extra,
  unlocked,
  isAvatar,
  plannedCount,
  locale,
  l10n,
}: WayHeaderPlaqueProps) {
  const [capTipOpen, setCapTipOpen] = useState(false);
  const openCount = activeWay.open_nodes.length;
  const totalCount = Math.max(1, activeWay.nodes.length);
  const pct = Math.min(100, Math.round((openCount / totalCount) * 100));
  const capstones = extra?.capstones ?? [];
  const themeStats = (extra?.themeStats ?? []).slice(0, 3);
  const gloss = extra?.gloss || activeWay.title || catalogMeta?.title || "";
  const daoQuote = extra?.daoQuote ?? "";

  return (
    <div
      className="dao-way-header-plaque"
      data-testid="way-header-plaque"
    >
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        className="dao-way-header-wm"
      />
      <div className="dao-way-header-row">
        <span className="ttd-kit-crest-socket dao-way-header-badge">
          <img
            src={resolveWayEmblem(activeWay.category)}
            alt=""
            aria-hidden="true"
            width={34}
            height={34}
            style={{ objectFit: "contain" }}
          />
        </span>

        <div className="dao-way-header-center">
          <div className="dao-row" style={{ gap: 6 }}>
            <h3 className="dao-card-title" style={{ margin: 0 }}>{activeWay.name}</h3>
            <span className="dao-way-cat-pill">{formatWayCategory(activeWay.category, locale)}</span>
            {isAvatar && (
              <span className="dao-way-cat-pill dao-way-avatar-pill" data-testid="way-avatar-badge">
                {trUiText(locale, "5th Avatar Slot", "Đạo thứ 5 (Hóa Thần)", "第五大道", l10n)}
              </span>
            )}
          </div>
          {gloss && <div className="dao-muted">{gloss}</div>}
          {daoQuote && (
            <div className="dao-way-quote" data-testid="way-header-quote">
              {daoQuote}
            </div>
          )}
        </div>
      </div>

      {/* Theme stat pills + cap progress bar + Capstones Tip Button */}
      <div className="dao-row" style={{ justifyContent: "space-between", position: "relative", marginTop: 6 }}>
        <div className="dao-row" style={{ gap: 4 }}>
          {themeStats.map((st) => (
            <span key={st} className="dao-way-theme-pill">
              {formatDaoStatName(st, locale)}
            </span>
          ))}
        </div>

        <div className="dao-way-cap-tip-anchor">
          <button
            type="button"
            className="ttd-btn ttd-btn-compact dao-icon-btn"
            data-testid="btn-way-capstones-tip"
            aria-expanded={capTipOpen}
            onClick={() => setCapTipOpen((v) => !v)}
            onMouseEnter={() => setCapTipOpen(true)}
            onMouseLeave={() => setCapTipOpen(false)}
          >
            <InlineSymbol id="badge_star_dao" size={14} />
            <span>
              {trUiText(locale, "Capstones", "Đỉnh Cao", "顶点", l10n)} ({capstones.length})
            </span>
          </button>

          {capTipOpen && capstones.length > 0 && (
            <div
              className="dao-way-cap-popover"
              role="tooltip"
              data-testid="way-capstones-tooltip"
            >
              <strong style={{ color: "var(--ttd-brass-bright)", fontSize: "var(--ttd-text-caption)" }}>
                {trUiText(locale, "Way Capstones & Rivals", "Đỉnh Cao & Đối Nghịch", "大道顶点与互斥", l10n)}
              </strong>
              {capstones.map((cap, i) => (
                <div key={`${cap.name}-${i}`} className="dao-way-cap-item">
                  <div className="dao-row" style={{ justifyContent: "space-between" }}>
                    <strong style={{ color: "var(--ttd-gold-tab)" }}>{cap.name}</strong>
                    {cap.notRun && (
                      <span className="dao-hover-badge-warn" data-testid="way-capstone-not-run">
                        <InlineSymbol id="status_warn" size={12} gapRight={4} />
                        <span>{trUiText(locale, "Out-of-fight", "Ngoài trận", "非战斗", l10n)}</span>
                      </span>
                    )}
                  </div>
                  {cap.closes && (
                    <div className="dao-hover-warn">
                      {trUiText(locale, `Price: ${cap.closes}`, `Cái giá: ${cap.closes}`, `代价：${cap.closes}`, l10n)}
                    </div>
                  )}
                  {cap.rivals.length > 0 && (
                    <div className="dao-muted">
                      {trUiText(locale, "Rivals:", "Đối nghịch:", "互斥：", l10n)} {cap.rivals.join(", ")}
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      </div>

      {/* Progress bar */}
      <div className="dao-way-progress-wrap">
        <div className="dao-row" style={{ justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
          <span className="dao-muted">
            {unlocked
              ? trUiText(locale, "Unlocked", "Đã mở", "已解锁", l10n)
              : trUiText(locale, "Preview", "Xem trước", "预览", l10n)}
            {plannedCount > 0 ? ` · +${plannedCount} ${trUiText(locale, "planned", "dự kiến", "规划", l10n)}` : ""}
          </span>
          <span style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
            {openCount}/{totalCount} ({pct}%)
          </span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 6, width: "100%" }}>
          <div
            style={{
              width: `${pct}%`,
              height: "100%",
              backgroundColor: "var(--ttd-brass-bright)",
              borderRadius: 2,
            }}
          />
        </div>
      </div>
    </div>
  );
}

/** Contextual guidance strip mirroring v1 `WayAdvisorStrip`. */
export function WayAdvisorStrip({
  hasPendingGlimpse,
  unlocked,
  unspentPoints,
  openCount,
  plannedCount = 0,
  locale,
  l10n,
}: {
  readonly hasPendingGlimpse: boolean;
  readonly unlocked: boolean;
  readonly unspentPoints: number;
  readonly openCount: number;
  /** Planned nodes of this Way. */
  readonly plannedCount?: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore;
}) {
  const message = hasPendingGlimpse
    ? trUiText(locale, "Advisor: Resolve your pending Glimpse above before planning Way nodes.", "Cố vấn: Hãy chọn hoặc từ chối cơ duyên đang chờ ở trên trước.", "指引：请先处理上方待决的大道灵光。", l10n)
    : !unlocked
      ? trUiText(locale, "Advisor: This Way is in preview mode. Use Glimpse to unlock its starting node.", "Cố vấn: Đại Đạo này đang ở chế độ xem trước. Hãy Cảm Ngộ để mở khóa.", "指引：此大道处于预览模式，请通过感悟开启起点。", l10n)
      : plannedCount > 0
        ? trUiText(locale, "Advisor: Review your planned route, then Apply it, or click a planned node to shorten it.", "Cố vấn: Xem lại lộ trình dự kiến rồi Áp dụng, hoặc nhấp một nút trong lộ trình để rút ngắn.", "指引：确认规划路线后点击“应用”，或点击已规划节点缩短路线。", l10n)
        : unspentPoints <= 0
          ? trUiText(locale, "Advisor: Shared pool is empty. Breakthrough or respec marks to expand further.", "Cố vấn: Đã hết điểm chung. Đột phá hoặc tẩy điểm để mở thêm.", "指引：共享点数已用完，突破或洗点后可继续延伸。", l10n)
          : openCount <= 1
            ? trUiText(locale, "Advisor: Select a branch node on the graph to queue your first Way route.", "Cố vấn: Chọn một nút nhánh trên tinh đồ để lập lộ trình Đại Đạo.", "指引：在星图上选中分支节点即可规划大道路径。", l10n)
            : trUiText(locale, "Advisor: Push toward a capstone for transformative build synergies (watch rivals).", "Cố vấn: Hướng tới Đỉnh Cao để mở khóa cơ chế đột phá (lưu ý nút đối nghịch).", "指引：向顶点推进以解锁质变效果（留意互斥节点）。", l10n);

  return (
    <div className="dao-way-advisor" data-testid="way-advisor-strip">
      <InlineSymbol id="sym_dao_mark" size={14} gapRight={5} />
      <span>{message}</span>
    </div>
  );
}
