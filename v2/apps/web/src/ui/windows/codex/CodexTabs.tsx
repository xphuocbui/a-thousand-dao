/**
 * Achievements, Origin Unlock Gallery, and Past-Lives Chronicle sub-tabs for Codex (`codex/`).
 * Handles both W11-10's `" [unlocked]"` full-catalog format and bare-unlocked-only payloads.
 */

import type { CodexStateView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  CODEX_EARNED_ICON,
  CODEX_MEMORIAL_ICON,
  resolveOriginBanner,
} from "./codex_helpers.js";

const UNLOCKED_SUFFIX = " [unlocked]";
const LOCKED_SUFFIX = " [locked]";
const DEFAULT_ACHIEVEMENTS_TOTAL = 50;

type ExtendedCodexStateView = CodexStateView & {
  readonly achievements_total?: number;
};

/** Parses Codex achievement rows without falsely marking full-catalog suffix-less rows unlocked (`RC15-8C-P3-01`). */
export function parseAchievements(
  rawList: readonly string[],
  reportedTotal?: number,
): {
  readonly items: readonly { readonly label: string; readonly unlocked: boolean }[];
  readonly unlockedCount: number;
  readonly totalCount: number;
} {
  const catalogTotal =
    typeof reportedTotal === "number" && reportedTotal > 0
      ? reportedTotal
      : DEFAULT_ACHIEVEMENTS_TOTAL;
  if (rawList.length === 0) {
    return { items: [], unlockedCount: 0, totalCount: catalogTotal };
  }
  const hasExplicitMarker = rawList.some(
    (raw) => raw.endsWith(UNLOCKED_SUFFIX) || raw.endsWith(LOCKED_SUFFIX),
  );
  if (hasExplicitMarker) {
    const items = rawList.map((raw) => {
      if (raw.endsWith(UNLOCKED_SUFFIX)) {
        return { label: raw.slice(0, -UNLOCKED_SUFFIX.length), unlocked: true };
      }
      if (raw.endsWith(LOCKED_SUFFIX)) {
        return { label: raw.slice(0, -LOCKED_SUFFIX.length), unlocked: false };
      }
      return { label: raw, unlocked: false };
    });
    return {
      items,
      unlockedCount: items.filter((a) => a.unlocked).length,
      totalCount: typeof reportedTotal === "number" && reportedTotal > 0 ? reportedTotal : items.length,
    };
  }
  // Suffix-less rows never default to unlocked (`RC15-8C-P3-01`); preserve catalog total clamp (`RC608-P3-14`).
  const totalCount = rawList.length > catalogTotal ? rawList.length : catalogTotal;
  return {
    items: rawList.map((raw) => ({ label: raw, unlocked: false })),
    unlockedCount: 0,
    totalCount,
  };
}

export function CodexOriginsTab({
  data,
  lang,
}: {
  readonly data: ExtendedCodexStateView;
  readonly lang: UiLang;
}) {
  const { items: parsedAchievements, unlockedCount, totalCount } = parseAchievements(
    data.achievements,
    data.achievements_total,
  );
  const progressDenom = Math.max(1, totalCount);
  return (
    <>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={16} height={16} />
            {uiText(lang, "Achievements Showcase", "Thành Tựu", "成就一览")}
          </span>
          <span style={SUBTLE_LABEL_STYLE} data-testid="codex-achievements-count">
            {unlockedCount} / {totalCount}
          </span>
        </h3>
        <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
          <div
            style={{
              height: "100%",
              width: `${Math.min(100, (unlockedCount / progressDenom) * 100).toFixed(1)}%`,
              backgroundColor: "var(--ttd-brass-bright)",
              borderRadius: 2,
            }}
          />
        </div>
        {parsedAchievements.length === 0 ? (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "No achievements unlocked yet.", "Chưa mở khóa thành tựu.", "尚未解锁任何成就。")}
          </div>
        ) : (
          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fill, minmax(175px, 1fr))",
              gap: 6,
            }}
          >
            {parsedAchievements.map((ach, idx) => (
              <div
                key={`${ach.label}-${idx}`}
                data-unlocked={ach.unlocked ? "true" : "false"}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "5px 7px",
                  borderRadius: 3,
                  border: `1px solid ${ach.unlocked ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                  backgroundColor: ach.unlocked ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
                  color: ach.unlocked ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                  opacity: ach.unlocked ? 1 : 0.68,
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: ach.unlocked ? 600 : 400,
                }}
              >
                {ach.unlocked ? (
                  <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={16} height={16} style={{ flexShrink: 0, objectFit: "contain" }} />
                ) : (
                  <img src="/assets/icons/ui/badge_lock_brass.png" alt="" aria-hidden="true" width={16} height={16} style={{ flexShrink: 0, objectFit: "contain", opacity: 0.72 }} />
                )}
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{ach.label}</span>
              </div>
            ))}
          </div>
        )}
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Unlocked Origins Gallery", "Xuất Thân Đã Mở", "已解锁出身")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.unlocked_origins.length}</span>
        </h3>
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(180px, 1fr))",
            gap: 8,
          }}
        >
          {data.unlocked_origins.map((orig, idx) => (
            <div
              key={orig}
              style={{
                borderRadius: 4,
                overflow: "hidden",
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-light)",
              }}
            >
              <img
                src={resolveOriginBanner(orig, idx)}
                alt={humanizeSlug(orig)}
                style={{ width: "100%", height: 50, objectFit: "cover", display: "block" }}
              />
              <div
                style={{
                  padding: "5px 8px",
                  fontSize: "var(--ttd-text-compact)",
                  fontWeight: 600,
                  color: "var(--ttd-ink-gilt)",
                }}
              >
                {humanizeSlug(orig)}
              </div>
            </div>
          ))}
        </div>
      </section>
    </>
  );
}

export function CodexLivesTab({
  data,
  lang,
}: {
  readonly data: CodexStateView;
  readonly lang: UiLang;
}) {
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} />
          {uiText(lang, "Past-Lives Chronicle", "Sử Ký Tiền Kiếp", "前世纪事")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>
      </h3>
      {data.past_lives.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.", "此为首世记载。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {data.past_lives.map((life) => (
            <article
              key={`life-${life.life_number}`}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 9,
                padding: "7px 9px",
                border: "1px solid var(--ttd-parchment-border)",
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={24} height={24} style={{ flexShrink: 0 }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)" }}>
                    #{life.life_number} {life.name}
                  </strong>
                  <span style={PILL_BADGE_STYLE}>{life.peak_realm}</span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {humanizeSlug(life.origin_id)} · {formatNum(life.years_lived, 0)}{" "}
                  {uiText(lang, "yr", "năm", "年")} · {life.ending}
                </div>
              </div>
            </article>
          ))}
        </div>
      )}
    </section>
  );
}
