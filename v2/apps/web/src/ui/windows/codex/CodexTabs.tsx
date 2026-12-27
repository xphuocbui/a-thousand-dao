/**
 * Achievements scroll, Origin Unlock Gallery, and Past-Lives Chronicle views for Codex (`codex/`).
 * Preserves `parseAchievements` (`UNLOCKED_SUFFIX`, `LOCKED_SUFFIX`, `unlocked: false`,
 * `data.achievement_rows`, `codex-achievements-count`, `data-unlocked`) while adopting v1 card layouts.
 */

import type { CodexAchievementDto, CodexStateView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  CODEX_EARNED_ICON,
  CODEX_MEMORIAL_ICON,
  formatCodexOriginTitle,
  resolveOriginBanner,
} from "./codex_helpers.js";

const UNLOCKED_SUFFIX = " [unlocked]";
const LOCKED_SUFFIX = " [locked]";
const DEFAULT_ACHIEVEMENTS_TOTAL = 50;

type ExtendedCodexStateView = Omit<CodexStateView, "achievement_rows"> & {
  readonly achievements_total?: number;
  readonly achievement_rows?: readonly CodexAchievementDto[];
};

/**
 * Parses Codex achievement rows (`RC16-8C-P1-06`, `IC-W16-M1-09`):
 * - Prefers structured `achievementRows` whenever provided and non-empty.
 * - Preserves explicit `" [unlocked]"` / `" [locked]"` suffix parsing.
 * - Never marks legacy suffix-less rows unlocked by default.
 */
export function parseAchievements(
  rawList: readonly string[],
  reportedTotal?: number,
  achievementRows?: readonly CodexAchievementDto[],
): {
  readonly items: readonly { readonly id?: string; readonly label: string; readonly unlocked: boolean }[];
  readonly unlockedCount: number;
  readonly totalCount: number;
} {
  const catalogTotal =
    typeof reportedTotal === "number" && reportedTotal > 0
      ? reportedTotal
      : DEFAULT_ACHIEVEMENTS_TOTAL;
  if (achievementRows !== undefined && achievementRows.length > 0) {
    const items = achievementRows.map((row) => ({
      id: row.id,
      label: row.name,
      unlocked: Boolean(row.unlocked),
    }));
    const unlockedCount = items.filter((a) => a.unlocked).length;
    const totalCount =
      typeof reportedTotal === "number" && reportedTotal > 0
        ? Math.max(reportedTotal, items.length)
        : items.length;
    return { items, unlockedCount, totalCount };
  }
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
  const totalCount = rawList.length > catalogTotal ? rawList.length : catalogTotal;
  return {
    items: rawList.map((raw) => ({ label: raw, unlocked: false })),
    unlockedCount: 0,
    totalCount,
  };
}

/** 11th Scroll: v1 Achievements completion header + brass gauge + full-width cards + Origins gallery. */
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
    data.achievement_rows,
  );
  const progressDenom = Math.max(1, totalCount);

  return (
    <section
      className="ttd-v1-inset"
      style={{
        flex: 1,
        minWidth: 0,
        minHeight: 0,
        display: "flex",
        flexDirection: "column",
        gap: 8,
        padding: "8px 10px",
        overflowY: "auto",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={18} height={18} />
          <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "ACHIEVEMENTS", "THÀNH TỰU", "成就录")}
          </h3>
        </span>
        <span style={{ ...SUBTLE_LABEL_STYLE, fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="codex-achievements-count">
          {unlockedCount} / {totalCount}
        </span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      <div className="ttd-kit-bar-trough" style={{ height: 10, flexShrink: 0 }}>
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
        <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          {parsedAchievements.map((ach, idx) => (
            <div
              key={`${ach.label}-${idx}`}
              data-unlocked={ach.unlocked ? "true" : "false"}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                padding: "6px 9px",
                borderRadius: 2,
                border: `1px solid ${ach.unlocked ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                backgroundColor: ach.unlocked ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-base)",
                color: ach.unlocked ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
              }}
            >
              <span style={{ display: "inline-flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                <img
                  src={ach.unlocked ? CODEX_EARNED_ICON : "/assets/icons/ui/badge_lock_brass.png"}
                  alt=""
                  aria-hidden="true"
                  width={18}
                  height={18}
                  style={{ flexShrink: 0, objectFit: "contain", opacity: ach.unlocked ? 1 : 0.72 }}
                />
                <strong style={{ fontSize: "var(--ttd-text-compact)", fontWeight: ach.unlocked ? 700 : 500 }}>
                  {ach.label}
                </strong>
              </span>
              <span
                style={{
                  padding: "1px 7px",
                  borderRadius: 2,
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 600,
                  backgroundColor: ach.unlocked ? "var(--ttd-codex-known-bg)" : "var(--ttd-parchment-recess)",
                  color: ach.unlocked ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)",
                  border: "1px solid var(--ttd-brass-line)",
                }}
              >
                {ach.unlocked ? uiText(lang, "Earned", "Đạt được", "已达成") : uiText(lang, "Locked", "Chưa mở", "未解锁")}
              </span>
            </div>
          ))}
        </div>
      )}

      {data.unlocked_origins.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 6 }}>
          <hr style={FILIGREE_RULE_STYLE} />
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Unlocked Origins Gallery", "Xuất Thân Đã Mở", "已解锁出身")}
            </strong>
            <span style={SUBTLE_LABEL_STYLE}>{data.unlocked_origins.length}</span>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(180px, 1fr))", gap: 8 }}>
            {data.unlocked_origins.map((orig, idx) => {
              const originTitle = formatCodexOriginTitle(orig, lang);
              return (
                <div
                  key={orig}
                  style={{
                    borderRadius: 2,
                    overflow: "hidden",
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-card)",
                  }}
                >
                  <img
                    src={resolveOriginBanner(orig, idx)}
                    alt={originTitle}
                    style={{ width: "100%", height: 50, objectFit: "cover", objectPosition: "50% 35%", display: "block" }}
                  />
                  <div style={{ padding: "5px 8px", fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: "var(--ttd-ink-gilt)" }}>
                    {originTitle}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}
    </section>
  );
}

/** 10th Scroll: v1 Past Lives memorial cards (paper inset, brass rim, `42x42` crest). */
export function CodexLivesTab({
  data,
  lang,
}: {
  readonly data: CodexStateView;
  readonly lang: UiLang;
}) {
  return (
    <section
      className="ttd-v1-inset"
      style={{
        flex: 1,
        minWidth: 0,
        minHeight: 0,
        display: "flex",
        flexDirection: "column",
        gap: 8,
        padding: "8px 10px",
        overflowY: "auto",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={18} height={18} />
          <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "PAST LIVES", "TIỀN KIẾP", "前世纪事")}
          </h3>
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      {data.past_lives.length === 0 ? (
        <div style={{ padding: "18px 12px", textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)", fontStyle: "italic" }}>
          {uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.", "此为首世记载。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {data.past_lives.map((life) => (
            <article
              key={`life-${life.life_number}`}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: "8px 10px",
                border: "2px solid var(--ttd-brass-bright)",
                borderRadius: 2,
                backgroundColor: "var(--ttd-parchment-card)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span
                style={{
                  width: 42,
                  height: 42,
                  flexShrink: 0,
                  display: "inline-flex",
                  alignItems: "center",
                  justifyContent: "center",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-lacquer-header)",
                  border: "1px solid var(--ttd-brass-bright)",
                }}
              >
                <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={28} height={28} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                  <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                    #{life.life_number} {life.name}
                  </strong>
                  <span style={PILL_BADGE_STYLE}>{life.peak_realm}</span>
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
                  {formatCodexOriginTitle(life.origin_id, lang)} · {formatNum(life.years_lived, 0)}{" "}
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
