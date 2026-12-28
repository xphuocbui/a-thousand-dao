/**
 * Sticky top Karma ledger pill bar for Succession (`V19` SU-01, Wave 25c parity).
 *
 * Displays live `karma_total`, itemized Karma earned breakdown (with Rosewood tooltip),
 * selected heir/rebirth/extra-perk spend, and remaining Karma with jade/vermilion seals.
 */

import { uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { SUCCESSION_SEAL_JADE, SUCCESSION_SEAL_VERMILION } from "./succession_helpers.js";
import type { KarmaBreakdownEntry } from "./succession_logic.js";

export interface SuccessionKarmaBarProps {
  readonly karmaTotal: number | null;
  readonly spendKarma: number | null;
  readonly breakdownEntries?: readonly KarmaBreakdownEntry[];
  readonly postDeath: boolean;
  readonly lang: UiLang;
}

/** Pinned Karma bar mounted in `<FullScreenParchmentShell stickyHeader={...}>`. */
export function SuccessionKarmaBar({
  karmaTotal,
  spendKarma,
  breakdownEntries = [],
  postDeath,
  lang,
}: SuccessionKarmaBarProps) {
  const spend = spendKarma ?? 0;
  const remaining = karmaTotal !== null ? karmaTotal - spend : null;
  const deficit = remaining !== null && remaining < 0;

  const breakdownText =
    breakdownEntries.length > 0
      ? breakdownEntries.map((e) => `${e.label}: ${e.points >= 0 ? `+${e.points}` : e.points}`).join("\n")
      : uiText(
          lang,
          "Earned from peak realm, major quests, patronage, and past-life carryover.",
          "Tích lũy từ cảnh giới đạt được, nhiệm vụ lớn, công trình và tiền kiếp.",
          "来自最高境界、重要任务、奇观赞助与前世结余。",
        );

  const karmaTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:succession:karma-breakdown",
    inlineFallback: buildInlineTooltip(
      "ui:succession:karma-breakdown",
      uiText(lang, "Karma Ledger Breakdown", "Chi Tiết Nghiệp Lực", "业力明细"),
      breakdownText,
      karmaTotal !== null ? `${karmaTotal} ${uiText(lang, "Karma", "Nghiệp", "业力")}` : null,
    ),
  });

  return (
    <div
      data-testid="succession-karma-bar"
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 10,
        flexWrap: "wrap",
        padding: "7px 12px",
        backgroundColor: "var(--ttd-lacquer-header)",
        color: "var(--ttd-gold-text)",
        fontSize: "var(--ttd-text-compact)",
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <div style={{ display: "inline-flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <span
          tabIndex={0}
          data-testid="succession-karma-breakdown-pill"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: "2px 9px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-bg)",
            cursor: "help",
          }}
          {...karmaTip}
        >
          <img src={SUCCESSION_SEAL_JADE} alt="" aria-hidden="true" width={14} height={14} />
          <span>{uiText(lang, "Karma:", "Nghiệp lực:", "业力：")}</span>
          <strong data-testid="succession-karma-total" style={{ color: "var(--ttd-gold-tab)" }}>
            {karmaTotal !== null ? karmaTotal : "—"}
          </strong>
        </span>

        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: "2px 9px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-bg)",
          }}
        >
          <span>{uiText(lang, "Spend:", "Chi phí:", "消耗：")}</span>
          <strong data-testid="succession-karma-spend">
            {spend} {uiText(lang, "Karma", "Nghiệp", "业力")}
          </strong>
        </span>

        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: "2px 9px",
            borderRadius: 2,
            border: `1px solid ${deficit ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-line)"}`,
            backgroundColor: deficit ? "var(--ttd-crimson-lacquer)" : "var(--ttd-codex-known-bg)",
            color: "var(--ttd-gold-tab)",
          }}
        >
          <img src={deficit ? SUCCESSION_SEAL_VERMILION : SUCCESSION_SEAL_JADE} alt="" aria-hidden="true" width={14} height={14} />
          <span>{uiText(lang, "Remaining:", "Còn lại:", "剩余：")}</span>
          <strong>{remaining !== null ? remaining : "—"}</strong>
        </span>

        {breakdownEntries.length > 0 && (
          <span
            data-testid="succession-karma-breakdown-chips"
            style={{ display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}
          >
            {breakdownEntries.map((entry) => (
              <span
                key={entry.key}
                style={{
                  padding: "1px 6px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: "var(--ttd-recess)",
                  color: "var(--ttd-gold-text)",
                }}
              >
                {entry.label} {entry.points >= 0 ? `+${entry.points}` : entry.points}
              </span>
            ))}
          </span>
        )}
      </div>

      <span
        style={{
          padding: "2px 9px",
          borderRadius: 2,
          border: `1px solid ${postDeath ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-bright)"}`,
          backgroundColor: postDeath ? "var(--ttd-crimson-lacquer)" : "var(--ttd-codex-known-bg)",
          color: "var(--ttd-gold-tab)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
        }}
      >
        {postDeath
          ? uiText(lang, "Fallen (Back Locked)", "Đã Vẫn Lạc", "已陨落（锁定）")
          : uiText(lang, "Living Lineage Planning", "Hoạch Định Truyền Thừa", "在世传承筹划")}
      </span>
    </div>
  );
}
