/**
 * Compact toggleable docked selected-node inspector for `DaoDoScreen` (`W21-05-03`).
 * Displays node title, kind, land, localized mods, effect links, trade-off, capability,
 * path step count, and inline contextual `Allocate (N) · Enter` / `Respec` buttons.
 * Zero `three` imports, zero raw `#hex`/`rgb`/`hsl` literals.
 */

import { useState } from "react";
import type { DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import {
  DEFAULT_OPEN_SCALE,
  NODE_FLAG_GATED,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_START,
  type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { RichMarkupText } from "../../components/EntityLink.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import type { DaoBootstrapBundle } from "./dao_data_client.js";
import { formatDaoAreaSlug, formatDaoStatKey } from "./dao_filters.js";

export interface DaoNodeInspectorProps {
  readonly payload: GraphScenePayload;
  readonly bundle: DaoBootstrapBundle;
  readonly nodeId: number;
  readonly isOpen: boolean;
  readonly plannedRoute: readonly number[];
  readonly canRespecSelected: boolean;
  readonly busy: boolean;
  readonly readOnly: boolean;
  readonly sceneRef: { current: DaoDoScene | null };
  readonly onAllocatePlan: () => void;
  readonly onRespecSelected: () => void;
  readonly onClose: () => void;
}

export function DaoNodeInspector({
  payload,
  bundle,
  nodeId,
  isOpen,
  plannedRoute,
  canRespecSelected,
  busy,
  readOnly,
  sceneRef,
  onAllocatePlan,
  onRespecSelected,
  onClose,
}: DaoNodeInspectorProps) {
  const [collapsed, setCollapsed] = useState(false);
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const dense = payload.denseByRaw.get(nodeId);
  if (dense === undefined) return null;

  const kc = payload.kindCodes[dense] ?? 0;
  const name = payload.names[dense] ?? `#${nodeId}`;
  const area = payload.areas[dense] ?? "exact";
  const areaLabel = formatDaoAreaSlug(area, locale);
  const flags = payload.flags[dense] ?? 0;
  const meta = bundle.catalogs.nodeMetaById.get(nodeId);
  const kindLabel =
    kc === NODE_KIND_START
      ? trUiText(locale, "Dao Source", "Đạo Nguyên", "道源", l10n)
      : kc === NODE_KIND_KEYSTONE
        ? trUiText(locale, "Keystone", "Then Chốt", "核心", l10n)
        : kc === NODE_KIND_NOTABLE
          ? trUiText(locale, "Notable", "Nút Lớn", "要穴", l10n)
          : kc === NODE_KIND_ROAD
            ? trUiText(locale, "Road", "Đạo Lộ", "道脉", l10n)
            : trUiText(locale, "Minor Mark", "Tiểu Văn", "小道纹", l10n);

  const statusText = isOpen
    ? trUiText(locale, "Allocated", "Đã mở", "已点亮", l10n)
    : plannedRoute.length > 0
      ? trUiText(
          locale,
          `Path: ${plannedRoute.length} step(s)`,
          `Đường nối: ${plannedRoute.length} bước`,
          `路径：${plannedRoute.length} 步`,
          l10n,
        )
      : trUiText(locale, "Unreachable", "Chưa nối tới", "暂未连通", l10n);

  const modLines: string[] = [];
  if (meta?.mods !== undefined && meta.mods.length > 0) {
    for (const m of meta.mods) {
      modLines.push(`${formatDaoStatKey(m.stat, locale)}: ${m.value >= 0 ? "+" : ""}${m.value}`);
    }
  } else if (meta?.desc) {
    modLines.push(
      meta.desc.replace(/\b([a-z][a-z0-9_]*):/g, (_m, k: string) => `${formatDaoStatKey(k, locale)}:`),
    );
  }
  const capInfo =
    meta?.cap !== null && meta?.cap !== undefined
      ? bundle.catalogs.capabilitiesById.get(meta.cap)
      : undefined;

  return (
    <aside
      className="dao-node-inspector"
      data-testid="dao-node-inspector"
      aria-label={trUiText(locale, "Selected Dao Node Inspector", "Bảng xem nút Đạo Đồ", "所选道图节点预览", l10n)}
    >
      <div className="dao-inspector-head">
        <div className="dao-inspector-title-wrap">
          <strong className="dao-inspector-title">{name}</strong>
          <span className="dao-muted">
            {kindLabel} · #{nodeId} · {areaLabel}
          </span>
        </div>
        <div className="dao-row">
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid="btn-inspector-collapse"
            aria-label={
              collapsed
                ? trUiText(locale, "Expand node inspector", "Mở rộng bảng nút", "展开节点详情", l10n)
                : trUiText(locale, "Collapse node inspector", "Thu gọn bảng nút", "收起节点详情", l10n)
            }
            onClick={() => setCollapsed((v) => !v)}
          >
            {collapsed ? "+" : "−"}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid="btn-inspector-close"
            aria-label={trUiText(locale, "Close node inspector", "Đóng bảng nút", "关闭节点详情", l10n)}
            onClick={onClose}
          >
            ×
          </button>
        </div>
      </div>

      {!collapsed && (
        <div className="dao-inspector-body">
          <div className="dao-inspector-status-row">
            <span className={`dao-inspector-badge ${isOpen ? "dao-inspector-badge-open" : ""}`}>
              {isOpen && <InlineSymbol id="check_done" size={14} gapRight={4} />}
              {statusText}
            </span>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid="btn-inspector-focus"
              onClick={() => sceneRef.current?.focusNode(nodeId, DEFAULT_OPEN_SCALE)}
            >
              {trUiText(locale, "Focus", "Tâm điểm", "居中", l10n)}
            </button>
          </div>

          {modLines.length > 0 && (
            <ul className="dao-inspector-mods">
              {modLines.map((line, idx) => (
                <li key={idx}>{line}</li>
              ))}
            </ul>
          )}

          {meta?.effect && (
            <div className="dao-inspector-note">
              <RichMarkupText
                markup={`${trUiText(locale, "Effect:", "Hiệu ứng:", "效果：", l10n)} [[${meta.effect}|${humanizeSlug(meta.effect)}]]`}
              />
            </div>
          )}

          {meta?.closes && (
            <div className="dao-inspector-tradeoff">
              {trUiText(locale, "Trade-off:", "Đánh đổi:", "代价：", l10n)} {meta.closes}
            </div>
          )}

          {capInfo !== undefined && (
            <div className="dao-inspector-note">
              {trUiText(locale, "Capability:", "Năng lực:", "能力：", l10n)} {capInfo.name}
            </div>
          )}

          {(flags & NODE_FLAG_GATED) !== 0 && (
            <div className="dao-inspector-tradeoff">
              <InlineSymbol id="lock" size={14} gapRight={4} />
              {trUiText(
                locale,
                "Chaos-gated: requires Hỗn Độn or all 5 pure roots.",
                "Khóa Hỗn Độn: cần Hỗn Độn hoặc ngũ hành thuần khiết.",
                "混沌门槛：需混沌灵根或五行纯根。",
                l10n,
              )}
            </div>
          )}

          {!readOnly && (
            <div className="dao-inspector-actions">
              {!isOpen && plannedRoute.length > 0 && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
                  data-testid="btn-inspector-allocate"
                  onClick={onAllocatePlan}
                >
                  {trUiText(
                    locale,
                    `Allocate (${plannedRoute.length}) · Enter`,
                    `Phân bổ (${plannedRoute.length}) · Enter`,
                    `分配 (${plannedRoute.length}) · Enter`,
                    l10n,
                  )}
                </button>
              )}
              {canRespecSelected && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy}
                  data-testid="btn-inspector-respec"
                  onClick={onRespecSelected}
                >
                  {trUiText(locale, "Respec", "Tẩy điểm", "洗点", l10n)}
                </button>
              )}
            </div>
          )}
        </div>
      )}
    </aside>
  );
}
