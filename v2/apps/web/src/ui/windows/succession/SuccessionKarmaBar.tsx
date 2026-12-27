/**
 * Sticky top Karma ledger pill bar for Succession (`V19` SU-01).
 *
 * Displays live `karma_total`, selected heir spend, and remaining Karma with
 * `seal_jade.png` / `seal_vermilion.png` without fabricating `earned + carried` breakdown.
 */

import { uiText, type UiLang } from "../../components/index.js";
import { SUCCESSION_SEAL_JADE, SUCCESSION_SEAL_VERMILION } from "./succession_helpers.js";

export interface SuccessionKarmaBarProps {
  readonly karmaTotal: number | null;
  readonly spendKarma: number | null;
  readonly postDeath: boolean;
  readonly lang: UiLang;
}

/** Pinned Karma bar mounted in `<FullScreenParchmentShell stickyHeader={...}>`. */
export function SuccessionKarmaBar({
  karmaTotal,
  spendKarma,
  postDeath,
  lang,
}: SuccessionKarmaBarProps) {
  const spend = spendKarma ?? 0;
  const remaining = karmaTotal !== null ? karmaTotal - spend : null;
  const deficit = remaining !== null && remaining < 0;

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
      <div style={{ display: "inline-flex", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: "2px 9px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-bg)",
          }}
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
          <strong>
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
