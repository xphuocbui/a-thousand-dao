/**
 * Great Sects warm-parchment card showcase matching v1 `08_sect.png` (`V11`).
 *
 * Renders `156x100` `2px` brass-framed native `1536x864` seat paintings via
 * `resolvePlaceArt(hqPlaceId)`, clickable `18px` underlined sect title links,
 * solo left-aligned dark carved `Visit the seat…` pills with `win_places.png`,
 * `10px` full-width brass filigree rule, and 2-step travel confirmation.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import type { SectView } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatNum, resolvePlaceArt, warmImageUrls, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  GREAT_SECTS_CATALOG,
  formatSectAlignment,
  trSect,
  type GreatSectCatalogEntry,
} from "./sect_helpers.js";

export interface SectGreatListProps {
  readonly activeSectId: string;
  readonly activeMemberCount: number;
  readonly liveSects: Readonly<Record<string, SectView>>;
  readonly catalog?: readonly GreatSectCatalogEntry[];
  readonly playerLocationId: string | null;
  readonly busy: boolean;
  readonly locked?: boolean;
  readonly onInspectSect: (sectId: string) => void;
  readonly onTravelToSeat: (hqPlaceId: string, sectName: string) => void;
  readonly maxVisible?: number;
  readonly rogueMode?: boolean;
  readonly highlightCurrent?: boolean;
  readonly onShowAll?: () => void;
  readonly lang: UiLang;
}

/** Renders v1-parity Great Sects parchment cards backed by live `SectView` counts. */
export function SectGreatList({
  activeSectId,
  activeMemberCount,
  liveSects,
  catalog = GREAT_SECTS_CATALOG,
  playerLocationId,
  busy,
  locked = false,
  onInspectSect,
  onTravelToSeat,
  maxVisible,
  rogueMode = false,
  highlightCurrent = true,
  onShowAll,
  lang,
}: SectGreatListProps) {
  const [armedTravelId, setArmedTravelId] = useState<string | null>(null);
  const [hoveredSectId, setHoveredSectId] = useState<string | null>(null);
  const [brokenArtIds, setBrokenArtIds] = useState<ReadonlySet<string>>(() => new Set());
  const entries = maxVisible !== undefined ? catalog.slice(0, maxVisible) : catalog;
  const hasMore = maxVisible !== undefined && catalog.length > maxVisible;

  useEffect(() => {
    const urls = entries.map((sect) => {
      const live = liveSects[sect.sectId];
      const hq = live?.hq_place_id ?? null;
      return hq !== null && hq.trim().length > 0 ? resolvePlaceArt(hq) : sect.bannerUrl;
    });
    urls.push("/assets/art/ui_banners/event_sect.png", "/assets/icons/ui/win_sect.png", "/assets/icons/ui/win_places.png");
    warmImageUrls(urls);
  }, [entries, liveSects]);

  return (
    <section style={{ ...PANEL_CARD_STYLE, padding: "8px 10px", gap: 6 }}>
      {rogueMode && (
        <div
          data-testid="sect-rogue-banner"
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            flexWrap: "wrap",
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-sepia-line)",
            backgroundColor: "var(--ttd-parchment-well)",
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)" }}>
            {trSect(lang, "Rogue cultivator (tán tu)", "Tán tu (chưa nhập tông)", "散修（无门无派）")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {trSect(lang, "You belong to no sect (tán tu).", "Bạn chưa thuộc tông môn nào (tán tu).", "你尚未拜入任何宗门（散修）。")}
          </span>
        </div>
      )}

      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 6,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            letterSpacing: "0.05em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          <img src="/assets/icons/ui/win_sect.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
          {trSect(lang, "GREAT SECTS", "ĐẠI TÔNG MÔN", "大宗门")}
        </span>
        {hasMore && onShowAll !== undefined && (
          <button
            type="button"
            className="ttd-tooltip-link"
            style={{ fontSize: "var(--ttd-text-small)" }}
            onClick={onShowAll}
          >
            {trSect(lang, `View all ${catalog.length} ›`, `Xem tất cả ${catalog.length} ›`, `查看全部 ${catalog.length} 个 ›`)}
          </button>
        )}
      </div>

      <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />

      <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.35 }}>
        {trSect(
          lang,
          "Sects recruit only at their seat: travel there to ask to join.",
          "Tông môn chỉ thu nhận tại sơn môn: hãy đến tổng đàn để bái sư.",
          "宗门仅在山门总坛收徒：前往总坛方可拜入。",
        )}
      </div>

      <div
        data-testid="great-sects-grid"
        style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(400px, 1fr))", gap: 6 }}
      >
        {entries.map((sect) => {
          const live = liveSects[sect.sectId];
          const isCurrent = sect.sectId === activeSectId;
          const showActiveBorder = highlightCurrent && isCurrent;
          const displayName = live?.name ?? sect.name;
          const memberCount = live !== undefined ? live.member_count : isCurrent ? activeMemberCount : null;
          const alignmentText =
            live !== undefined
              ? formatSectAlignment(live.alignment, lang)
              : trSect(lang, sect.alignmentEn, sect.alignmentVi, sect.alignmentZh);
          const hqPlaceId = live?.hq_place_id ?? null;
          const seatArtUrl =
            hqPlaceId !== null && hqPlaceId.trim().length > 0
              ? resolvePlaceArt(hqPlaceId)
              : sect.bannerUrl;
          const alreadyAtSeat =
            hqPlaceId !== null && playerLocationId !== null && hqPlaceId === playerLocationId;
          const isArmed = armedTravelId === sect.sectId;
          const isHovered = hoveredSectId === sect.sectId;
          const artBroken = brokenArtIds.has(sect.sectId);
          const cardTip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: sect.sectId,
            placement: "bottom-left",
            inlineFallback: buildInlineTooltip(
              sect.sectId,
              displayName,
              `${alignmentText} · ${trSect(lang, sect.specialtyEn, sect.specialtyVi, sect.specialtyZh)}${memberCount !== null ? ` · ${formatNum(memberCount, 0)} ${trSect(lang, "members", "đệ tử", "弟子")}` : ""}`,
              sect.seatLabel,
            ),
          });
          const travelTip = createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:sect:travel:${sect.sectId}`,
            placement: "top-left",
            disabled: !alreadyAtSeat,
            inlineFallback: buildInlineTooltip(
              `ui:sect:travel:${sect.sectId}`,
              trSect(lang, "Sect Seat", "Sơn môn", "宗门总坛"),
              trSect(lang, "Already at this sect seat.", "Đang ở sơn môn này.", "已身处此宗总坛。"),
            ),
          });

          return (
            <div
              key={sect.sectId}
              data-testid={`great-sect-card-${sect.sectId}`}
              onMouseEnter={() => setHoveredSectId(sect.sectId)}
              onMouseLeave={() => setHoveredSectId((prev) => (prev === sect.sectId ? null : prev))}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: "6px 8px",
                borderRadius: 2,
                border: showActiveBorder
                  ? "1.5px solid var(--ttd-brass-bright)"
                  : isHovered
                    ? "1px solid var(--ttd-brass-bright)"
                    : "1px solid var(--ttd-brass-dim)",
                backgroundColor: showActiveBorder || isHovered
                  ? "var(--ttd-parchment-card)"
                  : "var(--ttd-parchment-base)",
                transition: "background-color 110ms ease, border-color 110ms ease",
              }}
            >
              <div
                style={{
                  width: 156,
                  height: 100,
                  flexShrink: 0,
                  padding: 2,
                  borderRadius: 2,
                  overflow: "hidden",
                  border: "2px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-lacquer-deep)",
                  boxShadow: "0 1px 4px var(--ttd-shadow)",
                }}
              >
                <img
                  src={artBroken ? "/assets/art/ui_banners/event_sect.png" : seatArtUrl}
                  alt={displayName}
                  width={152}
                  height={96}
                  decoding="sync"
                  onError={() => {
                    if (!artBroken) {
                      setBrokenArtIds((prev) => {
                        const next = new Set(prev);
                        next.add(sect.sectId);
                        return next;
                      });
                    }
                  }}
                  style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 38%", display: "block" }}
                />
              </div>

              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                <button
                  type="button"
                  {...cardTip}
                  data-testid={`btn-sect-inspect-${sect.sectId}`}
                  onClick={() => onInspectSect(sect.sectId)}
                  style={{
                    alignSelf: "flex-start",
                    background: "none",
                    border: "none",
                    padding: 0,
                    fontFamily: "var(--ttd-font-body)",
                    fontSize: "var(--ttd-text-large)",
                    fontWeight: 600,
                    color: "var(--ttd-ink-dark)",
                    textDecoration: "underline",
                    textDecorationColor: "var(--ttd-sepia-line)",
                    textUnderlineOffset: 2,
                    textAlign: "left",
                    lineHeight: 1.2,
                    cursor: "pointer",
                  }}
                >
                  {displayName}
                  {sect.hanzi.length > 0 && (
                    <span style={{ marginLeft: 5, fontWeight: 500, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
                      {sect.hanzi}
                    </span>
                  )}
                </button>
                <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.25 }} data-testid={`great-sect-meta-${sect.sectId}`}>
                  {alignmentText} · {trSect(lang, sect.specialtyEn, sect.specialtyVi, sect.specialtyZh)}
                  {memberCount !== null
                    ? ` · ${formatNum(memberCount, 0)} ${trSect(lang, "members", "đệ tử", "弟子")}`
                    : ""}
                </div>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {trSect(lang, "seat", "sơn môn", "总坛")} {sect.seatLabel}
                </div>
                <div style={{ marginTop: 3, display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
                  {isArmed && hqPlaceId !== null ? (
                    <>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={busy || locked}
                        data-testid={`btn-sect-travel-confirm-${sect.sectId}`}
                        onClick={() => {
                          setArmedTravelId(null);
                          onTravelToSeat(hqPlaceId, displayName);
                        }}
                      >
                        {trSect(lang, "Confirm Travel (1s)", "Xác nhận (1 mùa)", "确认前往 (1季)")}
                      </button>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        onClick={() => setArmedTravelId(null)}
                      >
                        {trSect(lang, "Cancel", "Hủy", "取消")}
                      </button>
                    </>
                  ) : (
                    <span style={{ display: "inline-flex" }} {...travelTip}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busy || locked || hqPlaceId === null || alreadyAtSeat}
                        data-testid={`btn-sect-travel-${sect.sectId}`}
                        onClick={() => {
                          if (hqPlaceId !== null && !alreadyAtSeat) setArmedTravelId(sect.sectId);
                        }}
                        style={{
                          alignSelf: "flex-start",
                          minHeight: 34,
                          padding: "6px 12px",
                          borderRadius: 3,
                          fontSize: "var(--ttd-text-small)",
                        }}
                      >
                        <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                        {alreadyAtSeat
                          ? trSect(lang, "You are at its seat", "Đang tại sơn môn", "已身处总坛")
                          : trSect(lang, "Visit the seat…", "Tới sơn môn…", "前往总坛…")}
                      </button>
                    </span>
                  )}
                </div>
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}
