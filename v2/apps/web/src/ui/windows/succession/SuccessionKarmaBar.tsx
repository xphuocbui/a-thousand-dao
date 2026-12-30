/**
 * Sticky top Karma ledger pill bar for Succession (`V19` SU-01, Wave 25c parity).
 *
 * Displays live `karma_total`, itemized Karma earned breakdown (with Rosewood tooltip),
 * selected heir/rebirth/extra-perk spend, and remaining Karma with jade/vermilion seals.
 */

import { uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { SUCCESSION_SEAL_JADE, SUCCESSION_SEAL_VERMILION } from "./succession_helpers.js";
import type { KarmaBreakdownEntry, KarmaLedgerSummary } from "./succession_logic.js";

export interface SuccessionKarmaBarProps {
  readonly karmaTotal: number | null;
  readonly spendKarma: number | null;
  readonly breakdownEntries?: readonly KarmaBreakdownEntry[];
  /** Split of the balance into this life's deeds and the rest; omitted by callers with only entries. */
  readonly ledger?: KarmaLedgerSummary | undefined;
  readonly postDeath: boolean;
  readonly lang: UiLang;
}

/** Pinned Karma bar mounted in `<FullScreenParchmentShell stickyHeader={...}>`. */
export function SuccessionKarmaBar({
  karmaTotal,
  spendKarma,
  breakdownEntries = [],
  ledger,
  postDeath,
  lang,
}: SuccessionKarmaBarProps) {
  const spend = spendKarma ?? 0;
  const remaining = karmaTotal !== null ? karmaTotal - spend : null;
  const deficit = remaining !== null && remaining < 0;

  const entries = ledger?.entries ?? breakdownEntries;
  const status = ledger?.status ?? (entries.length === 0 ? null : postDeath ? "credited" : "projected");
  const freshBonus = ledger?.freshBonus ?? entries.reduce((sum, e) => sum + e.points, 0);
  const freshLabel =
    status === "credited"
      ? uiText(lang, `This life's deeds: +${freshBonus} (included)`, `Công quả đời này: +${freshBonus} (đã tính)`, `此世功业：+${freshBonus}（已计入）`)
      : status === "projected"
        ? uiText(lang, `If this life ended now: +${freshBonus}`, `Nếu đời này kết thúc lúc này: +${freshBonus}`, `若此世就此终结：+${freshBonus}`)
        : status === "none"
          ? uiText(lang, "No Karma deeds yet this life", "Đời này chưa có công quả", "此世尚无功业业力")
          : status === "first_life"
            ? uiText(lang, "Deed Karma starts from the second life", "Công quả tính từ kiếp thứ hai", "功业业力自第二世起计")
            : status === "ineligible"
              ? uiText(lang, "This life's deeds earn no Karma", "Công quả đời này không tích Nghiệp", "此世功业不计业力")
              : null;

  const breakdownText = [
    ...(freshLabel !== null ? [freshLabel] : []),
    ...entries.map((e) => `${e.label}: ${e.points >= 0 ? `+${e.points}` : e.points}`),
    ...(ledger !== undefined
      ? [uiText(lang, `Earlier lives and cultivation: ${ledger.otherKarma}`, `Tiền kiếp và tu vi: ${ledger.otherKarma}`, `前世与修为：${ledger.otherKarma}`)]
      : []),
  ].join(" · ");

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
            border: `1px solid ${deficit ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
            backgroundColor: deficit ? "var(--ttd-crimson-lacquer)" : "var(--ttd-codex-known-bg)",
            color: "var(--ttd-gold-tab)",
          }}
        >
          <img src={deficit ? SUCCESSION_SEAL_VERMILION : SUCCESSION_SEAL_JADE} alt="" aria-hidden="true" width={14} height={14} />
          <span>{uiText(lang, "Remaining:", "Còn lại:", "剩余：")}</span>
          <strong data-testid="succession-karma-remaining">{remaining !== null ? remaining : "—"}</strong>
        </span>

        {freshLabel !== null && (
          <span
            data-testid="succession-karma-breakdown-chips"
            data-status={status}
            style={{ display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}
          >
            <strong data-testid="succession-karma-fresh" style={{ color: "var(--ttd-gold-tab)" }}>{freshLabel}</strong>
            {entries.map((entry) => (
              <span
                key={entry.key}
                data-testid={`karma-chip-${entry.key}`}
                style={{
                  padding: "1px 6px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-brass-line)",
                  backgroundColor: "var(--ttd-lacquer-bg)",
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
          border: `1px solid ${postDeath ? "var(--ttd-brass-bright)" : "var(--ttd-brass-bright)"}`,
          backgroundColor: postDeath ? "var(--ttd-crimson-lacquer)" : "var(--ttd-codex-known-bg)",
          color: "var(--ttd-gold-tab)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
        }}
      >
        {postDeath
          ? uiText(lang, "This life has ended", "Đời này đã kết thúc", "此世已终")
          : uiText(lang, "Living Lineage Planning", "Hoạch Định Truyền Thừa", "在世传承筹划")}
      </span>
    </div>
  );
}
