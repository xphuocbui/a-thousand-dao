/**
 * Authoritative 3–5 line Seclusion Digest & per-season receipt card (`T-059`)
 * rendered inside `SeasonPauseBanner.tsx` (keeps `SeasonPauseBanner.tsx` compact).
 */

import { useState, type CSSProperties } from "react";
import type { SeclusionDigestDto, SeclusionSeasonReceiptDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import {
  buildSeclusionDigestBadges,
  buildSeclusionDigestLines,
  formatSeclusionVerbLabel,
  formatSeclusionWakeReason,
  type SeclusionDigestBadge,
} from "./seclusion_digest_format.js";

function sdText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

const CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 7,
  padding: "8px 10px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-light)",
  border: "1.5px solid var(--ttd-brass-bright)",
  color: "var(--ttd-ink-dark)",
};

function badgeStyle(tone: SeclusionDigestBadge["tone"]): CSSProperties {
  const base: CSSProperties = {
    display: "inline-flex",
    alignItems: "center",
    padding: "1px 6px",
    borderRadius: 2,
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    border: "1px solid var(--ttd-sepia-line)",
    backgroundColor: "var(--ttd-parchment-base)",
    color: "var(--ttd-ink-dark)",
  };
  if (tone === "positive") {
    return { ...base, borderColor: "var(--ttd-delta-pos)", backgroundColor: "var(--ttd-delta-pos-bg)", color: "var(--ttd-delta-pos)" };
  }
  if (tone === "warning") {
    return { ...base, borderColor: "var(--ttd-cinnabar)", color: "var(--ttd-cinnabar)" };
  }
  return base;
}

export interface SeclusionDigestPanelProps {
  readonly digest: SeclusionDigestDto;
  readonly seasonReceipts?: readonly SeclusionSeasonReceiptDto[] | null;
  readonly compact?: boolean;
  readonly hideHeader?: boolean;
  readonly locale: string;
}

const DEFAULT_RECEIPTS_PREVIEW = 4;

/** Renders the authoritative 3–5 line factual `SeclusionDigestDto` plus optional per-season timeline. */
export function SeclusionDigestPanel({
  digest,
  seasonReceipts,
  compact = false,
  hideHeader = false,
  locale,
}: SeclusionDigestPanelProps) {
  const [showAllReceipts, setShowAllReceipts] = useState(false);
  const [receiptsOpen, setReceiptsOpen] = useState(!compact);
  const verbLabel = formatSeclusionVerbLabel(digest.verb, locale);
  const wakeLabel = formatSeclusionWakeReason(digest.wake_reason, locale);
  const lines = buildSeclusionDigestLines(digest, locale);
  const badges = buildSeclusionDigestBadges(digest, locale);
  const receipts = seasonReceipts ?? [];
  const visibleReceipts = showAllReceipts
    ? receipts
    : receipts.slice(Math.max(0, receipts.length - DEFAULT_RECEIPTS_PREVIEW));
  const hiddenReceiptsCount = Math.max(0, receipts.length - visibleReceipts.length);

  const cardStyle: CSSProperties = compact
    ? { ...CARD_STYLE, gap: 4, padding: "5px 8px" }
    : CARD_STYLE;

  return (
    <div style={cardStyle} data-testid="seclusion-digest-card" data-seclusion-verb={digest.verb}>
      {!hideHeader && (
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          <span className="ttd-kit-crest-socket" style={{ width: 32, height: 32, flexShrink: 0 }}>
            <img
              src={digest.levels_gained > 0 || digest.realm_changed ? "/assets/icons/ui/medallion_breakthrough.png" : "/assets/icons/ui/medallion_world_happenings.png"}
              alt=""
              width={20}
              height={20}
              style={{ objectFit: "contain" }}
            />
          </span>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
              <strong data-testid="seclusion-digest-verb" style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-heading)" }}>
                {verbLabel}
              </strong>
              <span
                data-testid="seclusion-digest-seasons"
                style={{
                  padding: "1px 6px",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-tab-active-bg)",
                  border: "1px solid var(--ttd-brass-bright)",
                  color: "var(--ttd-tab-active-fg)",
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 700,
                }}
              >
                {sdText(
                  locale,
                  `${digest.seasons_elapsed} season${digest.seasons_elapsed === 1 ? "" : "s"}`,
                  `${digest.seasons_elapsed} mùa`,
                  `${digest.seasons_elapsed} 季`,
                )}
              </span>
            </div>
            <div data-testid="seclusion-digest-wake" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
              {sdText(locale, "Wake", "Tỉnh lại", "出关")}: {wakeLabel}
            </div>
          </div>
        </div>
      )}

      <div data-testid="seclusion-digest-stats" style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        {badges.map((b) => (
          <span key={b.id} data-testid={`seclusion-digest-badge-${b.id}`} style={badgeStyle(b.tone)}>
            {b.label}
          </span>
        ))}
      </div>

      <ul
        data-testid="seclusion-digest-lines"
        style={{
          margin: 0,
          paddingLeft: compact ? 16 : 18,
          display: "flex",
          flexDirection: "column",
          gap: compact ? 1 : 3,
          fontSize: compact ? "var(--ttd-text-xs)" : "var(--ttd-text-compact)",
          lineHeight: compact ? 1.26 : 1.38,
        }}
      >
        {lines.map((line, idx) => (
          <li key={`${idx}-${line.slice(0, 16)}`} data-testid={`seclusion-digest-line-${idx}`}>
            {line}
          </li>
        ))}
      </ul>

      {digest.newly_unlocked.length > 0 && (
        <div
          data-testid="seclusion-digest-unlocks"
          style={{
            display: "flex",
            alignItems: "center",
            flexWrap: "wrap",
            gap: 4,
            paddingTop: 4,
            borderTop: "1px solid var(--ttd-parchment-border)",
          }}
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
            {sdText(locale, "Newly Unlocked:", "Mới mở khóa:", "新解锁：")}
          </span>
          {digest.newly_unlocked.map((item) => (
            <span
              key={item}
              style={{
                padding: "1px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-delta-pos)",
                backgroundColor: "var(--ttd-delta-pos-bg)",
                color: "var(--ttd-delta-pos)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
              }}
            >
              {item}
            </span>
          ))}
        </div>
      )}

      {receipts.length > 0 && (
        <div
          data-testid="seclusion-digest-receipts"
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 3,
            paddingTop: 4,
            borderTop: "1px solid var(--ttd-parchment-border)",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
              {sdText(locale, `Season Receipts (${receipts.length})`, `Nhật ký từng mùa (${receipts.length})`, `逐季记录 (${receipts.length})`)}
            </span>
            <div style={{ display: "inline-flex", gap: 4 }}>
              {compact && (
                <button
                  type="button"
                  data-testid="btn-seclusion-receipts-expand"
                  onClick={() => setReceiptsOpen((v) => !v)}
                  style={{
                    padding: "1px 6px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-tab)",
                    color: "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 600,
                    cursor: "pointer",
                  }}
                >
                  {receiptsOpen ? sdText(locale, "Hide", "Ẩn", "收起") : sdText(locale, "Show", "Xem", "展开")}
                </button>
              )}
              {receiptsOpen && hiddenReceiptsCount > 0 && (
                <button
                  type="button"
                  data-testid="btn-seclusion-receipts-toggle"
                  onClick={() => setShowAllReceipts((v) => !v)}
                  style={{
                    padding: "1px 6px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-parchment-tab)",
                    color: "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 600,
                    cursor: "pointer",
                  }}
                >
                  {showAllReceipts
                    ? sdText(locale, "Recent only", "Chỉ gần đây", "仅看近期")
                    : sdText(locale, `Show all (${receipts.length})`, `Xem tất cả (${receipts.length})`, `查看全部 (${receipts.length})`)}
                </button>
              )}
            </div>
          </div>
          {receiptsOpen && visibleReceipts.map((r, idx) => (
            <div
              key={`${r.year}-${r.season}-${idx}`}
              data-testid={`seclusion-receipt-row-${r.year}-${r.season}`}
              style={{
                display: "flex",
                alignItems: "baseline",
                justifyContent: "space-between",
                gap: 6,
                padding: "3px 6px",
                borderRadius: 2,
                backgroundColor: r.levels_gained > 0 ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-base)",
                border: "1px solid var(--ttd-parchment-border)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <span style={{ fontWeight: r.levels_gained > 0 ? 700 : 500, color: r.levels_gained > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-dark)" }}>
                {r.line}
              </span>
              {r.highlight && r.highlight.trim().length > 0 && (
                <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600, flexShrink: 0 }}>
                  {r.highlight}
                </span>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
