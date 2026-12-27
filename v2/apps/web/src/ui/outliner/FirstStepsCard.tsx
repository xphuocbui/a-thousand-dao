/**
 * Dismissible Turn 1-12 4-item First Steps compass docked inside the right-hand
 * Outliner plate matching v1 `map_screen.gd:16668-16812` (`V03-02`, `V03-07`, `V03-16`).
 *
 * Wired strictly to existing `FrontendBlock.first_steps_dismissed` &
 * `FrontendBlock.first_steps_done` (zero Rust edits, decoupled from OnboardingHintBanner).
 * Strictly uses Rosewood CSS custom properties (ZERO raw `#hex`, ZERO `three`).
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { InlineSymbol } from "../components/InlineSymbol.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export type FirstStepId = "focus" | "abode" | "market" | "practice";

export const FIRST_STEPS_IDS: readonly FirstStepId[] = [
  "focus",
  "abode",
  "market",
  "practice",
];

export interface FirstStepsCardProps {
  readonly visible: boolean;
  readonly doneIds: readonly string[];
  readonly locale: string;
  readonly l10n?: L10nStore;
  readonly onActivateStep: (stepId: FirstStepId) => void;
  readonly onDismiss: () => void;
}

export interface FirstStepsVisibilityInput {
  readonly worldLoaded: boolean;
  readonly observerMode: boolean;
  readonly dismissed: boolean;
  readonly newPlayerHints: boolean;
  readonly doneIds: readonly string[];
  readonly elapsedSeasons?: number;
}

/** Pure v1 visibility gate (`map_screen.gd:16709-16728`): Turn 1-12, mortal, hints on, <4 done. */
export function shouldShowFirstStepsCard(input: FirstStepsVisibilityInput): boolean {
  if (!input.worldLoaded || input.observerMode || input.dismissed || !input.newPlayerHints) {
    return false;
  }
  const doneSet = new Set(input.doneIds);
  const doneCount = FIRST_STEPS_IDS.filter((id) => doneSet.has(id)).length;
  if (doneCount >= FIRST_STEPS_IDS.length) {
    return false;
  }
  if (input.elapsedSeasons !== undefined && input.elapsedSeasons >= 12) {
    return false;
  }
  return true;
}

interface FirstStepCopy {
  readonly id: FirstStepId;
  readonly key: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

const STEP_COPY: readonly FirstStepCopy[] = [
  {
    id: "focus",
    key: "ui.first_steps.step_focus",
    en: "Pick a Season Focus",
    vi: "Chọn Trọng Tâm mùa",
    zh: "选择本季重心",
  },
  {
    id: "abode",
    key: "ui.first_steps.step_abode",
    en: "Explore your Abode (A)",
    vi: "Xem Động Phủ (A)",
    zh: "查看洞府 (A)",
  },
  {
    id: "market",
    key: "ui.first_steps.step_market",
    en: "Visit the Market",
    vi: "Ghé Chợ",
    zh: "造访坊市",
  },
  {
    id: "practice",
    key: "ui.first_steps.step_practice",
    en: "Try a Practice Fight",
    vi: "Thử Đấu Tập",
    zh: "尝试切磋",
  },
];

const HEADER_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 5,
};

const TITLE_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  color: "var(--ttd-first-steps-title)",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

const DISMISS_BTN_STYLE: CSSProperties = {
  width: 20,
  height: 20,
  padding: 0,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: 3,
  border: "1px solid var(--ttd-rail-full-border)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-outliner-collapse-fg)",
  fontSize: "var(--ttd-text-compact)",
  lineHeight: 1,
  cursor: "pointer",
  flexShrink: 0,
};

const RULE_STYLE: CSSProperties = {
  height: 1,
  backgroundColor: "var(--ttd-rail-divider)",
  margin: "1px 0 2px",
};

const LIST_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 2,
};

const PENDING_RING_STYLE: CSSProperties = {
  width: 12,
  height: 12,
  borderRadius: "50%",
  border: "1.5px solid var(--ttd-brass-bright)",
  display: "inline-block",
  flexShrink: 0,
  boxSizing: "border-box",
};

function resolveFirstStepsText(
  l10n: L10nStore | undefined,
  locale: string,
  key: string,
  en: string,
  vi: string,
  zh: string,
): string {
  if (locale === PSEUDO_LOCALE) {
    return pseudoTransform(en);
  }
  if (l10n !== undefined && locale !== "zh_CN") {
    const out = l10n.t(key);
    if (out.length > 0 && !out.startsWith("[MISSING:")) {
      return out;
    }
  }
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Renders v1's dismissible 4-item First Steps compass card above the Outliner. */
export function FirstStepsCard({
  visible,
  doneIds,
  locale,
  l10n,
  onActivateStep,
  onDismiss,
}: FirstStepsCardProps) {
  const title = resolveFirstStepsText(
    l10n,
    locale,
    "ui.first_steps.title",
    "First Steps",
    "Khởi Đầu",
    "初入仙途",
  );
  const dismissTip = resolveFirstStepsText(
    l10n,
    locale,
    "ui.first_steps.dismiss_tip",
    "Hide the First Steps compass for this life.",
    "Ẩn bảng Khởi Đầu trong kiếp này.",
    "本世隐藏初入仙途指引。",
  );
  const dismissTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:first_steps:dismiss",
    inlineFallback: buildInlineTooltip("ui:first_steps:dismiss", title, dismissTip),
    disabled: !visible,
    placement: "top-left",
  });
  if (!visible) {
    return null;
  }
  const doneSet = new Set(doneIds);

  return (
    <section
      className="ttd-first-steps-card"
      aria-label={title}
      data-testid="first-steps-card"
    >
      <div style={HEADER_STYLE}>
        <img
          src="/assets/icons/ui/status_star.png"
          alt=""
          width={13}
          height={13}
          style={{ objectFit: "contain", flexShrink: 0 }}
        />
        <span style={TITLE_STYLE}>{title}</span>
        <button
          type="button"
          style={DISMISS_BTN_STYLE}
          {...dismissTipProps}
          aria-label={dismissTip}
          data-testid="first-steps-dismiss"
          onClick={onDismiss}
        >
          ×
        </button>
      </div>
      <div style={RULE_STYLE} aria-hidden="true" />
      <div style={LIST_STYLE}>
        {STEP_COPY.map((step) => {
          const isDone = doneSet.has(step.id);
          const stepText = resolveFirstStepsText(
            l10n,
            locale,
            step.key,
            step.en,
            step.vi,
            step.zh,
          );
          return (
            <button
              key={step.id}
              type="button"
              className={`ttd-first-steps-item ${isDone ? "ttd-first-steps-item-done" : ""}`}
              data-testid={`first-steps-item-${step.id}`}
              data-step-done={isDone ? "true" : "false"}
              onClick={() => onActivateStep(step.id)}
            >
              {isDone ? (
                <InlineSymbol id="check_done" size={14} testId={`first-steps-done-icon-${step.id}`} />
              ) : (
                <span aria-hidden="true" style={PENDING_RING_STYLE} />
              )}
              <span
                style={{
                  flex: 1,
                  minWidth: 0,
                  overflow: "hidden",
                  textOverflow: "ellipsis",
                  whiteSpace: "nowrap",
                }}
              >
                {stepText}
              </span>
            </button>
          );
        })}
      </div>
    </section>
  );
}
