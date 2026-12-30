/**
 * Extracted milestone card & isolation notice components for `ObserverJournalOverlay.tsx`
 * (keeps `ObserverJournalOverlay.tsx` <= 420 LOC).
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import { PILL_BADGE_STYLE, uiText, type UiLang } from "../components/index.js";
import { formatUnlockStamp, type JournalMilestoneSpec, type JournalUnlockStamp } from "./observer_journal_data.js";

export function JournalIsolationNotice({ lang }: { readonly lang: UiLang }) {
  return (
    <div
      data-testid="journal-isolation-notice"
      style={{
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "6px 9px",
        borderRadius: 2,
        border: "1px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-parchment-tab)",
        color: "var(--ttd-ink-dark)",
        fontSize: "var(--ttd-text-xs)",
        lineHeight: 1.35,
      }}
    >
      <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={18} height={18} style={{ flexShrink: 0 }} />
      <span>
        {uiText(
          lang,
          "Sandbox-isolated chronicle: Thiên Đạo Journal milestones are recorded strictly in Observer & Sandbox sessions and never unlock or alter mortal playthrough achievements.",
          "Biên niên cô lập Sandbox: Cột mốc Nhật Ký Thiên Đạo chỉ ghi nhận trong Quan Sát & Thiên Đạo và hoàn toàn tách biệt với thành tựu phàm trần.",
          "沙盒独立纪事：天道日志里程碑仅记录于观想与沙盒局，与凡人成就严格隔离。",
        )}
      </span>
    </div>
  );
}

export function JournalMilestoneCard({
  ms,
  unlocked,
  stamp,
  lang,
}: {
  readonly ms: JournalMilestoneSpec;
  readonly unlocked: boolean;
  /** When it was recorded; `null` for a locked card or an older save without a stamp. */
  readonly stamp: JournalUnlockStamp | null;
  readonly lang: UiLang;
}) {
  const when = formatUnlockStamp(stamp, lang);
  return (
    <article
      data-testid={`journal-milestone-${ms.id}`}
      data-recorded={unlocked ? "true" : "false"}
      style={{
        display: "flex",
        alignItems: "flex-start",
        gap: 10,
        padding: "8px 10px",
        borderRadius: 2,
        border: unlocked ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
        backgroundColor: unlocked ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
        opacity: unlocked ? 1 : 0.82,
      }}
    >
      <div style={{ position: "relative", width: 44, height: 44, flexShrink: 0 }}>
        <img
          src={ms.icon}
          alt=""
          width={44}
          height={44}
          style={{
            width: 44,
            height: 44,
            borderRadius: 3,
            objectFit: "contain",
            padding: 4,
            backgroundColor: "var(--ttd-lacquer-header)",
            border: `1.5px solid ${unlocked ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
            filter: unlocked ? undefined : "grayscale(0.75)",
          }}
        />
        <img
          src={unlocked ? "/assets/icons/ui/achievement_earned.png" : "/assets/icons/ui/badge_lock_brass.png"}
          alt=""
          width={16}
          height={16}
          style={{ position: "absolute", right: -3, bottom: -3 }}
        />
      </div>
      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
            {uiText(lang, ms.en, ms.vi, ms.zh)}
          </strong>
          <span
            style={{
              ...PILL_BADGE_STYLE,
              backgroundColor: unlocked ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
              color: unlocked ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-muted)",
            }}
          >
            {unlocked
              ? uiText(lang, "Recorded", "Đã ghi chép", "已载录")
              : uiText(lang, "Unrecorded", "Chưa ghi chép", "未载录")}
          </span>
        </div>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", lineHeight: 1.35 }}>
          {uiText(lang, ms.descEn, ms.descVi, ms.descZh)}
        </p>
        <div data-testid={`journal-stamp-${ms.id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {unlocked
            ? when !== null
              ? uiText(lang, `Recorded in ${when}`, `Ghi chép vào ${when}`, `载录于${when}`)
              : uiText(lang, "Recorded; date not kept in this save", "Đã ghi chép; bản lưu này không giữ ngày", "已载录；此存档未保留日期")
            : uiText(lang, "Not yet recorded in this sandbox chronicle.", "Chưa ghi nhận trong biên niên sử này.", "尚未在本局沙盒纪事中达成。")}
        </div>
      </div>
    </article>
  );
}
