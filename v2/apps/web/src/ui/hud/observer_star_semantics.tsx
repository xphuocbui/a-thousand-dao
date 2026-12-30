/**
 * The one definition of watch priority (`T-079`), matching `ticker/observer_pause.rs`:
 * two stars pause the clock when a trigger fires, one star is only recorded.
 */

import { uiText, type UiLang } from "../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export type WatchStarLevel = 1 | 2;

export interface WatchStarMeta {
  readonly icon: string;
  readonly label: string;
  readonly tip: string;
}

export function watchStarMeta(star: WatchStarLevel, lang: UiLang): WatchStarMeta {
  return star === 2
    ? {
        icon: "/assets/icons/ui/badge_watch_star_double.png",
        label: uiText(lang, "Pause", "Dừng", "暂停"),
        tip: uiText(lang, "Two stars: pauses the clock when an Auto-Pause trigger fires.", "Hai sao: dừng đồng hồ khi điều kiện Tự dừng xảy ra.", "双星：触发自动暂停条件时暂停时钟。"),
      }
    : {
        icon: "/assets/icons/ui/badge_watch_star.png",
        label: uiText(lang, "Notify", "Báo", "提醒"),
        tip: uiText(lang, "One star: recorded in the feed, never pauses the clock.", "Một sao: chỉ ghi vào dòng tin, không dừng đồng hồ.", "单星：仅记入动态，不会暂停时钟。"),
      };
}

/** Shows the current priority; clicking switches to the other one. */
export function WatchStarButton({
  id,
  name,
  star,
  busy,
  lang,
  onCycle,
}: {
  readonly id: string;
  readonly name: string;
  readonly star: WatchStarLevel;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCycle: (next: WatchStarLevel) => void;
}) {
  const meta = watchStarMeta(star, lang);
  const next: WatchStarLevel = star === 2 ? 1 : 2;
  const nextLabel = watchStarMeta(next, lang).label;
  return (
    <button
      type="button"
      disabled={busy}
      data-testid={`btn-watch-star-${id}`}
      data-star-level={star}
      aria-label={uiText(lang, `${name}: ${meta.label}. Switch to ${nextLabel}.`, `${name}: ${meta.label}. Đổi sang ${nextLabel}.`, `${name}：${meta.label}。切换为${nextLabel}。`)}
      {...createTooltipTriggerProps<HTMLButtonElement>({
        entityKey: `ui:watch:star:${id}`,
        inlineFallback: buildInlineTooltip(`ui:watch:star:${id}`, meta.label, meta.tip),
        placement: "bottom-left",
      })}
      onClick={() => onCycle(next)}
      style={{ display: "inline-flex", alignItems: "center", gap: 3, padding: "2px 6px", border: "1px solid var(--ttd-sepia-line)", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)", fontWeight: 600, cursor: busy ? "not-allowed" : "pointer", opacity: busy ? 0.55 : 1 }}
    >
      <img src={meta.icon} alt="" width={14} height={14} />
      <span>{meta.label}</span>
    </button>
  );
}

/** Two-line key for both priorities. */
export function WatchStarLegend({ lang }: { readonly lang: UiLang }) {
  return (
    <div data-testid="watch-star-legend" style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
      {([2, 1] as const).map((star) => {
        const meta = watchStarMeta(star, lang);
        return (
          <span key={star} style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src={meta.icon} alt="" width={14} height={14} />
            <span><strong>{meta.label}</strong> · {meta.tip}</span>
          </span>
        );
      })}
    </div>
  );
}
