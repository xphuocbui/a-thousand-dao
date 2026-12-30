/**
 * Sect join surfaces driven by the server's `SectJoinEligibilityDto` (`T-066`):
 * - `SectJoinReasonList`: every unmet gate with a lock icon (`sect_window.gd` `_build_join`)
 * - `SectSeatJoinCard`: 1-click join for a rogue standing at a sect's seat or branch hall
 */

import type { SectView } from "@ttd/bridge-types";
import { EntityLink, formatNum, type UiLang } from "../../components/index.js";
import { resolveJoinGate, type SectJoinGate } from "./sect_contracts.js";
import { trSect } from "./sect_helpers.js";

/** Lists each unmet join gate; renders nothing when the sect would accept the player. */
export function SectJoinReasonList({ gate, testId }: { readonly gate: SectJoinGate; readonly testId?: string }) {
  if (gate.canJoin || gate.reasons.length === 0) return null;
  return (
    <ul
      {...(testId !== undefined ? { "data-testid": testId } : {})}
      style={{ margin: 0, padding: 0, listStyle: "none", display: "flex", flexWrap: "wrap", columnGap: 14, rowGap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}
    >
      {gate.reasons.map((r) => (
        <li key={r.code} data-reason={r.code} style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_lock_brass.png" alt="" width={13} height={13} style={{ objectFit: "contain", flexShrink: 0 }} />
          {r.text}
        </li>
      ))}
    </ul>
  );
}

export interface SectSeatJoinCardProps {
  readonly sect: SectView;
  readonly disabled: boolean;
  readonly lang: UiLang;
  readonly onJoin: (sectId: string) => void;
}

/** Offers to join the sect the rogue is standing at, or says exactly why it refuses. */
export function SectSeatJoinCard({ sect, disabled, lang, onJoin }: SectSeatJoinCardProps) {
  const gate = resolveJoinGate(sect, null, lang);
  const standing = formatNum(sect.player_standing ?? 0, 0);
  return (
    <section
      data-testid="sect-seat-join-card"
      data-can-join={gate.canJoin ? "true" : "false"}
      style={{
        display: "flex",
        alignItems: "center",
        gap: 10,
        padding: "8px 10px",
        borderRadius: 2,
        border: `1.5px solid ${gate.canJoin ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
        backgroundColor: "var(--ttd-parchment-card)",
      }}
    >
      <img
        src={gate.canJoin ? "/assets/ui/ornaments/seal_jade.png" : "/assets/icons/ui/win_sect.png"}
        alt=""
        width={30}
        height={30}
        style={{ objectFit: "contain", flexShrink: 0 }}
      />
      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>
          {trSect(lang, "You stand at ", "Bạn đang ở ", "你身处")}
          <EntityLink entityKey={sect.sect_id} label={sect.name} targetKind="sect" />
        </div>
        {gate.canJoin ? (
          <div data-testid="sect-seat-join-ok" style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-jade)" }}>
            {trSect(
              lang,
              `It would take you as an Outer Disciple. Standing ${standing}.`,
              `Tông môn sẵn lòng nhận bạn làm Ngoại Môn Đệ Tử. Uy tín ${standing}.`,
              `此宗愿收你为外门弟子。声望 ${standing}。`,
            )}
          </div>
        ) : (
          <SectJoinReasonList gate={gate} testId="sect-seat-join-reasons" />
        )}
      </div>
      <button
        type="button"
        className={gate.canJoin ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-btn ttd-btn-compact"}
        disabled={disabled || !gate.canJoin}
        data-testid="btn-sect-seat-join"
        onClick={() => onJoin(sect.sect_id)}
        style={{ flex: "none", whiteSpace: "nowrap" }} // inline: `.ttd-parchment-window .ttd-btn` sets `flex: 1` and outranks the compact class
      >
        {trSect(lang, "Join this sect", "Gia nhập tông môn", "拜入此宗")}
      </button>
    </section>
  );
}
