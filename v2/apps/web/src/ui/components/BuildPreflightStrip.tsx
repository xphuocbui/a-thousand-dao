/**
 * Reusable Rosewood build pre-flight strip mirroring `build_preflight_strip.gd`.
 *
 * Supports painted verdict/warning/lock icons, Okabe-Ito colourblind semantic tokens,
 * crimson strikethrough on `only_tag`-stripped arts, Cost/Gate chip strip,
 * Breakthrough Extras C¹ Soft-Knee badge, `apply_stat_tile_override` styling helper,
 * and `"+N more"` overflow expansion (zero raw `#hex`/`rgb`/`hsl`).
 */

import { useState, type CSSProperties } from "react";
import { navigateToWindow } from "./window_runtime.js";
import { SUBTLE_LABEL_STYLE, formatNum, uiText, type UiLang } from "./panel_styles.js";
import { useDocumentColorblind } from "./asset_resolvers.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export type PreflightTone = "ok" | "warn" | "error" | "neutral";
export type PreflightIconKind = "lock" | "warn" | "strike" | "ok";

export interface PreflightBadgeItem {
  readonly id: string;
  readonly label: string;
  readonly detail?: string;
  readonly tone: PreflightTone;
  readonly icon?: PreflightIconKind;
  readonly strikethrough?: boolean;
  readonly targetKind?: string;
  readonly targetSubject?: string;
  readonly targetSection?: string;
}

export interface PreflightCostGateConfig {
  readonly costLt?: number;
  readonly costText?: string;
  readonly costOk?: boolean;
  readonly seasons?: number;
  readonly seasonsText?: string;
  readonly realmGate?: string;
  readonly gateOk?: boolean;
  readonly ready?: boolean;
  readonly readyText?: string;
}

export interface BreakthroughSoftKneeData {
  readonly rawExtrasPp: number;
  readonly effectiveExtrasPp: number;
  readonly softKneePp: number;
  readonly ceilingPp: number;
  readonly overflowPp: number;
  readonly backlashMitigationFrac: number;
}

export interface PreflightStatOverrideEntry {
  readonly statKey: string;
  readonly before: string;
  readonly after: string;
  readonly sourceName: string;
  readonly severity: "error" | "warn";
}

export interface StatTileOverridePresentation {
  readonly valueText: string;
  readonly noteText: string;
  readonly borderColor: string;
  readonly bgColor: string;
  readonly inkColor: string;
  readonly tooltipTitle: string;
  readonly tooltipSubtitle: string;
  readonly tooltipBody: string;
}

export interface BuildPreflightStripProps {
  readonly title?: string;
  readonly items: readonly PreflightBadgeItem[];
  readonly lang?: UiLang;
  readonly compact?: boolean;
  readonly testId?: string;
  readonly maxVisible?: number;
  readonly costGate?: PreflightCostGateConfig | null;
  readonly breakthroughExtras?: BreakthroughSoftKneeData | null;
  readonly onSelectItem?: (item: PreflightBadgeItem) => void;
}

const PREFLIGHT_ICON_URLS: Readonly<Record<PreflightIconKind, string>> = {
  lock: "/assets/icons/ui/badge_lock_brass.png",
  warn: "/assets/icons/ui/badge_warn_brass.png",
  strike: "/assets/icons/ui/badge_verdict_no.png",
  ok: "/assets/icons/ui/badge_verdict_yes.png",
};

function toneVars(tone: PreflightTone, colorblind: boolean): { readonly border: string; readonly bg: string; readonly fg: string } {
  switch (tone) {
    case "error":
      return colorblind
        ? { border: "var(--ttd-delta-neg-wood)", bg: "var(--ttd-danger-high-bg)", fg: "var(--ttd-delta-neg)" }
        : { border: "var(--ttd-crimson-edge)", bg: "var(--ttd-crimson-lacquer)", fg: "var(--ttd-gold-text)" };
    case "warn":
      return { border: "var(--ttd-amber-wood)", bg: "var(--ttd-amber-paper)", fg: "var(--ttd-gold-text)" };
    case "ok":
      return colorblind
        ? { border: "var(--ttd-delta-pos-wood)", bg: "var(--ttd-delta-pos-bg)", fg: "var(--ttd-delta-pos)" }
        : { border: "var(--ttd-jade)", bg: "var(--ttd-jade-dim)", fg: "var(--ttd-surface-ink)" };
    case "neutral":
      return { border: "var(--ttd-brass-line)", bg: "var(--ttd-surface-card)", fg: "var(--ttd-surface-ink)" };
  }
}

/**
 * Mirrors v1 `BuildPreflightStrip.apply_stat_tile_override`: computes override value,
 * source note, Okabe-Ito-safe semantic styling tokens, and hover tooltip copy for a stat tile.
 */
export function resolveStatTileOverride(
  override: PreflightStatOverrideEntry,
  baseShown: string,
  statTitle: string,
  lang: UiLang,
): StatTileOverridePresentation {
  const before =
    override.before.trim().length > 0 && override.before !== "0"
      ? override.before
      : baseShown || override.before;
  const after = override.after.trim().length > 0 ? override.after : "0";
  const isErr = override.severity === "error";
  const valueText = `${before} → ${after}`;
  const noteText = uiText(
    lang,
    `Overridden by ${override.sourceName}`,
    `Ghi đè bởi ${override.sourceName}`,
    `被 ${override.sourceName} 覆盖`,
  );
  const tooltipBody = uiText(
    lang,
    `${override.sourceName} overrides ${statTitle} from ${before} to ${after}.`,
    `${override.sourceName} ghi đè ${statTitle} từ ${before} thành ${after}.`,
    `${override.sourceName} 将 ${statTitle} 由 ${before} 覆写为 ${after}。`,
  );
  return {
    valueText,
    noteText,
    borderColor: isErr ? "var(--ttd-delta-neg)" : "var(--ttd-amber-wood)",
    bgColor: isErr ? "var(--ttd-danger-high-bg)" : "var(--ttd-danger-mid-bg)",
    inkColor: isErr ? "var(--ttd-delta-neg)" : "var(--ttd-delta-warn)",
    tooltipTitle: statTitle,
    tooltipSubtitle: valueText,
    tooltipBody,
  };
}

/** Formats v1 C¹ soft-knee explanation lines (`6.0 pp` 1:1, logarithmic above, uncapped `>10 pp` backlash damping). */
export function formatBreakthroughSoftKneeLines(
  extras: BreakthroughSoftKneeData,
  lang: UiLang,
): readonly string[] {
  const rawS = formatNum(extras.rawExtrasPp, 1);
  const effS = formatNum(extras.effectiveExtrasPp, 1);
  const kneeS = formatNum(extras.softKneePp, 1);
  const ceilS = formatNum(extras.ceilingPp, 0);
  const overS = formatNum(extras.overflowPp, 1);
  const mitS = formatNum(extras.backlashMitigationFrac * 100, 1);
  const line1 = uiText(
    lang,
    `Pill extras: ${rawS} pp raw → +${effS} pp chance (C¹ soft-knee: 1:1 up to ${kneeS} pp, logarithmic above ${kneeS} pp).`,
    `Phụ trợ đan dược: ${rawS} pp gốc → +${effS} pp tỷ lệ (đường cong mềm C¹: 1:1 đến ${kneeS} pp, logarit trên ${kneeS} pp).`,
    `丹药额外加成：原始 ${rawS} pp → +${effS} pp 成功率（C¹ 软拐点：${kneeS} pp 内 1:1，超出按对数衰减）。`,
  );
  const line2 =
    extras.overflowPp > 0.001
      ? uiText(
          lang,
          `Overflow above ${ceilS} pp (+${overS} pp) mitigates failed-breakthrough backlash by −${mitS}% (uncapped).`,
          `Phần dư trên ${ceilS} pp (+${overS} pp) giảm phản phệ khi thất bại đi −${mitS}% (không trần).`,
          `超出 ${ceilS} pp 部分（+${overS} pp）可无上限减免突破失败反噬 −${mitS}%。`,
        )
      : uiText(
          lang,
          `Extras above ${ceilS} pp continuously mitigate failed-breakthrough backlash (uncapped).`,
          `Phụ trợ vượt ${ceilS} pp tiếp tục giảm phản phệ khi thất bại (không giới hạn).`,
          `超过 ${ceilS} pp 的额外加成将持续无上限减免失败反噬。`,
        );
  return [line1, line2];
}

/** Compact Rosewood pill displaying Breakthrough Extras C¹ Soft-Knee & uncapped backlash mitigation. */
export function BreakthroughSoftKneeBadge({
  extras,
  lang = "en",
  compact = false,
}: {
  readonly extras: BreakthroughSoftKneeData;
  readonly lang?: UiLang;
  readonly compact?: boolean;
}) {
  const colorblind = useDocumentColorblind();
  const hasOverflow = extras.overflowPp > 0.001;
  const pal = toneVars(hasOverflow ? "ok" : "neutral", colorblind);
  const rawS = formatNum(extras.rawExtrasPp, 1);
  const effS = formatNum(extras.effectiveExtrasPp, 1);
  const kneeS = formatNum(extras.softKneePp, 1);
  const ceilS = formatNum(extras.ceilingPp, 0);
  const mitS = formatNum(extras.backlashMitigationFrac * 100, 1);
  const summary = hasOverflow
    ? uiText(
        lang,
        `Breakthrough Extras C¹ Soft-Knee: ${rawS}→+${effS} pp (>${ceilS} pp: −${mitS}% backlash)`,
        `Đường Cong Mềm C¹ Phụ Trợ: ${rawS}→+${effS} pp (>${ceilS} pp: −${mitS}% phản phệ)`,
        `突破加成 C¹ 软拐点：${rawS}→+${effS} pp（>${ceilS} pp：反噬 −${mitS}%）`,
      )
    : uiText(
        lang,
        `Breakthrough Extras C¹ Soft-Knee: ${rawS}→+${effS} pp (knee ${kneeS} pp; >${ceilS} pp cuts backlash)`,
        `Đường Cong Mềm C¹ Phụ Trợ: ${rawS}→+${effS} pp (ngưỡng ${kneeS} pp; >${ceilS} pp giảm phản phệ)`,
        `突破加成 C¹ 软拐点：${rawS}→+${effS} pp（拐点 ${kneeS} pp；>${ceilS} pp 减反噬）`,
      );
  const lines = formatBreakthroughSoftKneeLines(extras, lang);
  const tipProps = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:preflight:bt_soft_knee",
    inlineFallback: buildInlineTooltip(
      "ui:preflight:bt_soft_knee",
      uiText(lang, "Breakthrough Extras (C¹ Soft-Knee)", "Phụ Trợ Đột Phá (Đường Cong Mềm C¹)", "突破额外加成（C¹ 软拐点）"),
      lines.join(" "),
      `+${effS} pp`,
    ),
  });
  return (
    <span
      tabIndex={0}
      data-testid="preflight-bt-soft-knee"
      {...tipProps}
      style={{ display: "inline-flex", alignItems: "center", gap: 5, padding: compact ? "2px 6px" : "3px 8px", borderRadius: 3, border: `1px solid ${pal.border}`, backgroundColor: pal.bg, color: pal.fg, fontSize: "var(--ttd-text-xs)", lineHeight: 1.25 }}
    >
      <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" aria-hidden="true" width={13} height={13} style={{ flexShrink: 0, objectFit: "contain" }} />
      <span>{summary}</span>
    </span>
  );
}

/** Wrapping Cost / Seasons / Gate / Ready chip strip mirroring `build_cost_gate_chips`. */
export function PreflightCostGateRow({
  config,
  lang = "en",
}: {
  readonly config: PreflightCostGateConfig;
  readonly lang?: UiLang;
}) {
  const colorblind = useDocumentColorblind();
  const chips: Array<{
    readonly id: string;
    readonly icon: string;
    readonly text: string;
    readonly tone: PreflightTone;
  }> = [];
  const costTxt =
    config.costText && config.costText.trim().length > 0
      ? config.costText
      : config.costLt !== undefined
        ? `${formatNum(config.costLt, 0)} LT`
        : "";
  if (costTxt.length > 0) {
    chips.push({
      id: "cost",
      icon: "/assets/icons/hud/res_linh_thach.png",
      text: costTxt,
      tone: config.costOk === false ? "error" : "neutral",
    });
  }
  const timeTxt =
    config.seasonsText && config.seasonsText.trim().length > 0
      ? config.seasonsText
      : config.seasons !== undefined && config.seasons > 0
        ? uiText(
            lang,
            `${config.seasons} ${config.seasons === 1 ? "season" : "seasons"}`,
            `${config.seasons} mùa`,
            `${config.seasons} 季`,
          )
        : "";
  if (timeTxt.length > 0) {
    chips.push({
      id: "seasons",
      icon: "/assets/icons/symbols/sym_time.png",
      text: timeTxt,
      tone: "neutral",
    });
  }
  if (config.realmGate && config.realmGate.trim().length > 0) {
    const ok = config.gateOk !== false;
    chips.push({
      id: "gate",
      icon: ok ? "/assets/icons/hud/res_cultivation.png" : "/assets/icons/ui/badge_lock_brass.png",
      text: config.realmGate,
      tone: ok ? "ok" : "error",
    });
  }
  if (config.ready !== undefined) {
    const readyText =
      config.readyText ??
      (config.ready
        ? uiText(lang, "Ready", "Sẵn sàng", "就绪")
        : uiText(lang, "Short", "Thiếu", "不足"));
    chips.push({
      id: "ready",
      icon: config.ready ? PREFLIGHT_ICON_URLS.ok : PREFLIGHT_ICON_URLS.warn,
      text: readyText,
      tone: config.ready ? "ok" : "error",
    });
  }
  if (chips.length === 0) return null;
  return (
    <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="preflight-cost-gate-row">
      {chips.map((ch) => {
        const pal = toneVars(ch.tone, colorblind);
        return (
          <span
            key={ch.id}
            data-testid={`preflight-cost-chip-${ch.id}`}
            style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 7px", borderRadius: 3, border: `1px solid ${pal.border}`, backgroundColor: pal.bg, color: pal.fg, fontSize: "var(--ttd-text-xs)", fontWeight: 600, fontVariantNumeric: "tabular-nums" }}
          >
            <img src={ch.icon} alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            <span>{ch.text}</span>
          </span>
        );
      })}
    </div>
  );
}

/** Displays compact Rosewood pre-flight badges with painted icons, Okabe-Ito tokens, strikethrough, and drill-downs. */
export function BuildPreflightStrip({
  title,
  items,
  lang = "en",
  compact = false,
  testId = "build-preflight-strip",
  maxVisible,
  costGate = null,
  breakthroughExtras = null,
  onSelectItem,
}: BuildPreflightStripProps) {
  const colorblind = useDocumentColorblind();
  const [expanded, setExpanded] = useState(false);

  const stripStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: compact ? 4 : 6,
    padding: compact ? "5px 7px" : "7px 9px",
    border: "1px solid var(--ttd-surface-border)",
    borderRadius: 4,
    backgroundColor: "var(--ttd-surface-recess)",
    color: "var(--ttd-surface-ink)",
  };

  const handleClick = (item: PreflightBadgeItem): void => {
    if (onSelectItem !== undefined) {
      onSelectItem(item);
      return;
    }
    if (item.targetKind !== undefined && item.targetKind.length > 0) {
      navigateToWindow(item.targetKind, item.targetSubject ?? "", item.targetSection ?? "");
    }
  };

  const errorCount = items.filter((it) => it.tone === "error").length;
  const warnCount = items.filter((it) => it.tone === "warn").length;
  const visibleCap = maxVisible !== undefined && maxVisible > 0 && !expanded ? maxVisible : items.length;
  const visibleItems = items.slice(0, visibleCap);
  const hiddenCount = Math.max(0, items.length - visibleItems.length);

  return (
    <div
      style={stripStyle}
      data-testid={testId}
      data-colorblind={colorblind ? "true" : "false"}
      role="region"
      aria-label={title ?? uiText(lang, "Preflight checks", "Kiểm tra trước", "行前检查")}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={SUBTLE_LABEL_STYLE}>
          {title ?? uiText(lang, "Pre-Flight Check", "Kiểm Tra Chuẩn Bị", "战前准备检查")}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-surface-muted)", fontVariantNumeric: "tabular-nums" }}>
          {errorCount > 0 && warnCount > 0
            ? `${errorCount} ${uiText(lang, "critical", "nguy cấp", "严重")} · ${warnCount} ${uiText(lang, warnCount === 1 ? "warning" : "warnings", "cảnh báo", "警告")}`
            : errorCount > 0
              ? `${errorCount} ${uiText(lang, "critical", "nguy cấp", "严重")}`
              : warnCount > 0
                ? `${warnCount} ${uiText(lang, warnCount === 1 ? "warning" : "warnings", "cảnh báo", "警告")}`
                : uiText(lang, "Ready", "Sẵn sàng", "已就绪")}
        </span>
      </div>

      {costGate !== null && <PreflightCostGateRow config={costGate} lang={lang} />}

      {items.length === 0 ? (
        <div style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)", color: colorblind ? "var(--ttd-delta-pos)" : "var(--ttd-jade)" }}>
          <img src={PREFLIGHT_ICON_URLS.ok} alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
          {uiText(lang, "All readiness checks clear.", "Tất cả kiểm tra đều ổn.", "全部就绪检查已通过。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          {visibleItems.map((item) => {
            const palette = toneVars(item.tone, colorblind);
            const clickable = onSelectItem !== undefined || (item.targetKind !== undefined && item.targetKind.length > 0);
            const iconKind =
              item.icon ??
              (item.tone === "error" ? "lock" : item.tone === "warn" ? "warn" : "ok");
            const badgeStyle: CSSProperties = {
              display: "inline-flex",
              alignItems: "center",
              gap: 5,
              padding: compact ? "2px 6px" : "3px 8px",
              borderRadius: 3,
              border: `1px solid ${palette.border}`,
              backgroundColor: palette.bg,
              color: palette.fg,
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-xs)",
              lineHeight: 1.3,
              cursor: clickable ? "pointer" : "default",
              textAlign: "left",
            };
            const labelStyle: CSSProperties | undefined = item.strikethrough
              ? {
                  textDecorationLine: "line-through",
                  textDecorationColor: colorblind ? "var(--ttd-delta-neg-wood)" : "var(--ttd-cinnabar-light)",
                  textDecorationThickness: "2px",
                }
              : undefined;

            const showInlineDetail = item.detail !== undefined && (!compact || expanded);
            const content = (
              <>
                <img src={PREFLIGHT_ICON_URLS[iconKind]} alt="" aria-hidden="true" width={13} height={13} style={{ flexShrink: 0, objectFit: "contain", display: "block" }} />
                <span style={labelStyle} data-strikethrough={item.strikethrough ? "true" : undefined}>{item.label}</span>
                {showInlineDetail && <span style={{ opacity: 0.85 }}>· {item.detail}</span>}
              </>
            );
            const ariaLabel = item.detail ? `${item.label} — ${item.detail}` : item.label;
            const detailTitle = item.detail ?? undefined;
            const tipProps =
              compact && item.detail !== undefined
                ? createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:preflight:${item.id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:preflight:${item.id}`,
                      item.label,
                      item.detail,
                    ),
                  })
                : undefined;
            const badgeNode = clickable ? (
              <button
                key={item.id}
                type="button"
                style={badgeStyle}
                aria-label={ariaLabel}
                data-testid={`preflight-badge-${item.id}`}
                data-tone={item.tone}
                data-detail={detailTitle}
                onClick={() => handleClick(item)}
              >
                {content}
              </button>
            ) : (
              <span
                key={item.id}
                style={badgeStyle}
                aria-label={ariaLabel}
                data-testid={`preflight-badge-${item.id}`}
                data-tone={item.tone}
                data-detail={detailTitle}
              >
                {content}
              </span>
            );
            return tipProps !== undefined ? (
              <span key={item.id} tabIndex={clickable ? undefined : 0} style={{ display: "inline-flex" }} {...tipProps}>
                {badgeNode}
              </span>
            ) : (
              badgeNode
            );
          })}
          {hiddenCount > 0 && (
            <button
              type="button"
              data-testid="preflight-overflow-toggle"
              onClick={() => setExpanded(true)}
              style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: compact ? "2px 6px" : "3px 8px", borderRadius: 3, border: "1px dashed var(--ttd-brass-line)", backgroundColor: "var(--ttd-surface-card)", color: "var(--ttd-surface-ink)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 700, cursor: "pointer" }}
            >
              +{hiddenCount} {uiText(lang, "more", "nữa", "项更多")}
            </button>
          )}
          {expanded && maxVisible !== undefined && items.length > maxVisible && (
            <button
              type="button"
              data-testid="preflight-overflow-collapse"
              onClick={() => setExpanded(false)}
              style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: compact ? "2px 6px" : "3px 8px", borderRadius: 3, border: "1px dashed var(--ttd-brass-line)", backgroundColor: "var(--ttd-surface-card)", color: "var(--ttd-surface-ink)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 600, cursor: "pointer" }}
            >
              {uiText(lang, "Less", "Thu gọn", "收起")}
            </button>
          )}
        </div>
      )}

      {breakthroughExtras !== null && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          <BreakthroughSoftKneeBadge extras={breakthroughExtras} lang={lang} compact={compact} />
        </div>
      )}
    </div>
  );
}
