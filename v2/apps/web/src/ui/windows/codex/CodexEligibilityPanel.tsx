/** Active-life achievement eligibility: what kind of run this is, and which tracks it can still earn. */

import { PILL_BADGE_STYLE, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { buildEligibilityModel, type EligibilityFact, type EligibilitySource, type EligibilityStatus } from "./codex_eligibility.js";

const STATUS_COLOR: Readonly<Record<EligibilityStatus, string>> = {
  eligible: "var(--ttd-delta-pos)",
  blocked: "var(--ttd-delta-neg)",
  unknown: "var(--ttd-ink-muted)",
};

const FACT_COLOR: Readonly<Record<EligibilityFact["tone"], string>> = {
  good: "var(--ttd-delta-pos)",
  bad: "var(--ttd-delta-neg)",
  plain: "var(--ttd-ink-dark)",
};

function statusText(status: EligibilityStatus, lang: UiLang): string {
  if (status === "eligible") return `✓ ${uiText(lang, "Eligible", "Đủ điều kiện", "符合条件")}`;
  if (status === "blocked") return `✗ ${uiText(lang, "Blocked", "Bị khóa", "已封锁")}`;
  return uiText(lang, "Not reported", "Chưa rõ", "未知");
}

export interface RootTierPipsProps {
  /** Tiers actually reached; the gaps between them stay open. */
  readonly tiers: readonly number[];
  readonly testId: string;
  readonly lang: UiLang;
}

/** Five numbered pips: one per spirit-root tier with which Deity Transformation has been reached. */
export function RootTierPips({ tiers, testId, lang }: RootTierPipsProps) {
  const done = uiText(lang, `${tiers.length} of 5 root tiers`, `${tiers.length}/5 bậc linh căn`, `灵根品阶 ${tiers.length}/5`);
  const tip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:codex:${testId}`,
    inlineFallback: buildInlineTooltip(
      `ui:codex:${testId}`,
      uiText(lang, "Deity Transformation by Spirit Root", "Hóa Thần theo Bậc Linh Căn", "各品灵根化神"),
      uiText(
        lang,
        "Each pip is a root tier (1 to 5 elements). It lights once any of your lives reaches Deity Transformation with that many elements.",
        "Mỗi ô là một bậc linh căn (1 đến 5 hệ). Ô sáng khi có một kiếp đạt Hóa Thần với đúng số hệ đó.",
        "每格代表一种灵根品阶（一至五系）。任一世以该品阶臻至化神即点亮。",
      ),
      done,
    ),
  });
  return (
    <span data-testid={testId} role="img" aria-label={done} tabIndex={0} style={{ display: "inline-flex", alignItems: "center", gap: 3 }} {...tip}>
      {[1, 2, 3, 4, 5].map((tier) => {
        const lit = tiers.includes(tier);
        return (
          <span
            key={tier} data-tier={tier} data-lit={lit ? "true" : "false"}
            style={{
              width: 16, height: 16, borderRadius: "50%", display: "inline-flex", alignItems: "center", justifyContent: "center",
              fontSize: "var(--ttd-text-xs)", fontWeight: 700, lineHeight: 1, border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: lit ? "var(--ttd-codex-known-bg)" : "transparent", color: lit ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)",
            }}
          >
            {tier}
          </span>
        );
      })}
    </span>
  );
}

export interface CodexEligibilityPanelProps {
  readonly source: EligibilitySource;
  readonly rootTiers: readonly number[];
  readonly lang: UiLang;
}

export function CodexEligibilityPanel({ source, rootTiers, lang }: CodexEligibilityPanelProps) {
  const { tracks, facts } = buildEligibilityModel(source, lang);
  return (
    <div
      data-testid="codex-eligibility-banner"
      style={{ display: "flex", flexDirection: "column", gap: 5, padding: "7px 9px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
        <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-compact)" }}>{uiText(lang, "Active-Life Eligibility", "Điều Kiện Kiếp Hiện Tại", "当前人生资格")}</strong>
        {facts.map((fact) => (
          <span key={fact.id} data-testid={`codex-elig-fact-${fact.id}`} style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-card)", color: FACT_COLOR[fact.tone] }}>{fact.label}</span>
        ))}
      </div>
      {tracks.map((track) => (
        <div key={track.id} data-testid={`codex-elig-track-${track.id}`} data-status={track.status} style={{ display: "flex", alignItems: "baseline", gap: 8 }}>
          <strong style={{ width: 84, flexShrink: 0 }}>{track.label}</strong>
          <span style={{ width: 96, flexShrink: 0, fontWeight: 700, color: STATUS_COLOR[track.status] }}>{statusText(track.status, lang)}</span>
          <span style={{ flex: 1, minWidth: 0 }}>{track.reasons.join(" ")}</span>
        </div>
      ))}
      <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <strong>{uiText(lang, "Deity Transformation root tiers", "Bậc linh căn đã Hóa Thần", "已化神灵根品阶")}</strong>
        <RootTierPips tiers={rootTiers} testId="codex-root-tier-pips" lang={lang} />
        <span>{rootTiers.length}/5</span>
      </div>
    </div>
  );
}
