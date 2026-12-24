/**
 * Great Sects warm-parchment card showcase matching v1 `05_sect.png`.
 *
 * Displays live member counts, alignments, and seat IDs from `SectView` across
 * ALL 7 Great Sects (zero hardcoded 6/7 omissions). "Visit the seat..." triggers
 * real travel (`run_turn_verb: travel`), while "Inspect" opens the sect view.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { SectView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatNum, type UiLang } from "../../components/index.js";
import { GREAT_SECTS_CATALOG, formatSectAlignment, trSect } from "./sect_helpers.js";

export interface SectGreatListProps {
  readonly activeSectId: string;
  readonly activeMemberCount: number;
  readonly liveSects: Readonly<Record<string, SectView>>;
  readonly busy: boolean;
  readonly onInspectSect: (sectId: string) => void;
  readonly onTravelToSeat: (hqPlaceId: string, sectName: string) => void;
  readonly maxVisible?: number;
  readonly onShowAll?: () => void;
  readonly lang: UiLang;
}

/** Renders v1-parity Great Sects parchment cards backed by live `SectView` counts. */
export function SectGreatList({
  activeSectId,
  activeMemberCount,
  liveSects,
  busy,
  onInspectSect,
  onTravelToSeat,
  maxVisible,
  onShowAll,
  lang,
}: SectGreatListProps) {
  const entries =
    maxVisible !== undefined ? GREAT_SECTS_CATALOG.slice(0, maxVisible) : GREAT_SECTS_CATALOG;
  const hasMore = maxVisible !== undefined && GREAT_SECTS_CATALOG.length > maxVisible;

  return (
    <section style={{ ...PANEL_CARD_STYLE, padding: "7px 9px", gap: 6 }}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 6,
          paddingBottom: 3,
          borderBottom: "1px solid var(--ttd-parchment-border)",
        }}
      >
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: 13.5,
            fontWeight: 700,
            letterSpacing: "0.04em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-dark)",
          }}
        >
          <img src="/assets/icons/ui/win_sect.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trSect(lang, "GREAT SECTS", "ĐẠI TÔNG MÔN", "大宗门")}
        </span>
        {hasMore && onShowAll !== undefined && (
          <button
            type="button"
            className="ttd-tooltip-link"
            style={{ fontSize: 11 }}
            onClick={onShowAll}
          >
            {trSect(lang, `View all ${GREAT_SECTS_CATALOG.length} ›`, `Xem tất cả ${GREAT_SECTS_CATALOG.length} ›`, `查看全部 ${GREAT_SECTS_CATALOG.length} 个 ›`)}
          </button>
        )}
      </div>

      <img
        src="/assets/ui/ornaments/divider_brass_filigree.png"
        alt=""
        aria-hidden="true"
        style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.72, display: "block" }}
      />

      <div style={{ fontSize: 11, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
        {trSect(
          lang,
          "Sects recruit only at their seat: travel there to ask to join.",
          "Tông môn chỉ thu nhận tại sơn môn: hãy đến tổng đàn để bái sư.",
          "宗门仅在山门总坛收徒：请前往总坛拜入。",
        )}
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {entries.map((sect) => {
          const live = liveSects[sect.sectId];
          const isCurrent = sect.sectId === activeSectId;
          const displayName = live?.name ?? sect.name;
          const memberCount = live !== undefined ? live.member_count : isCurrent ? activeMemberCount : null;
          const alignmentText =
            live !== undefined
              ? formatSectAlignment(live.alignment)
              : trSect(lang, sect.alignmentEn, sect.alignmentVi, sect.alignmentZh);
          const hqPlaceId = live?.hq_place_id ?? null;

          return (
            <div
              key={sect.sectId}
              data-testid={`great-sect-card-${sect.sectId}`}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: "5px 7px",
                borderRadius: 3,
                border: isCurrent ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                backgroundColor: isCurrent ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-recess)",
                boxShadow: "inset 0 1px 0 var(--ttd-parchment-light)",
              }}
            >
              <div
                style={{
                  width: 110,
                  height: 58,
                  flexShrink: 0,
                  borderRadius: 2,
                  overflow: "hidden",
                  border: "1px solid var(--ttd-sepia-line)",
                  backgroundColor: "var(--ttd-lacquer-deep)",
                  boxShadow: "0 1px 4px var(--ttd-shadow)",
                }}
              >
                <img src={sect.bannerUrl} alt={displayName} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
              </div>

              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                <div style={{ fontSize: 14, fontWeight: 700, color: "var(--ttd-ink-dark)", textDecoration: "underline", textDecorationColor: "var(--ttd-sepia-line)", textUnderlineOffset: 2, lineHeight: 1.2 }}>
                  {displayName}{" "}
                  <span style={{ fontWeight: 500, fontSize: 12.5, color: "var(--ttd-ink-muted)" }}>{sect.hanzi}</span>
                </div>
                <div style={{ fontSize: 11, color: "var(--ttd-ink-dark)" }} data-testid={`great-sect-meta-${sect.sectId}`}>
                  {alignmentText} · {trSect(lang, sect.specialtyEn, sect.specialtyVi, sect.specialtyZh)}
                  {memberCount !== null
                    ? ` · ${formatNum(memberCount, 0)} ${trSect(lang, "members", "đệ tử", "弟子")}`
                    : ""}
                </div>
                <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {trSect(lang, "seat", "sơn môn", "总坛")} {sect.seatLabel}
                </div>
                <div style={{ marginTop: 2, display: "flex", flexWrap: "wrap", gap: 5 }}>
                  <button
                    type="button"
                    disabled={busy || hqPlaceId === null}
                    data-testid={`btn-sect-travel-${sect.sectId}`}
                    onClick={() => {
                      if (hqPlaceId !== null) onTravelToSeat(hqPlaceId, displayName);
                    }}
                    style={{
                      display: "inline-flex",
                      alignItems: "center",
                      gap: 5,
                      padding: "3px 9px",
                      borderRadius: 3,
                      border: "1px solid var(--ttd-brass-bright)",
                      backgroundColor: "var(--ttd-tab-active-bg)",
                      color: "var(--ttd-gold-tab)",
                      fontFamily: "var(--ttd-font-body)",
                      fontSize: 11,
                      fontWeight: 600,
                      cursor: busy || hqPlaceId === null ? "not-allowed" : "pointer",
                      opacity: busy || hqPlaceId === null ? 0.55 : 1,
                    }}
                  >
                    <img src="/assets/icons/ui/sect_founded.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                    {trSect(lang, "Visit the seat...", "Tới sơn môn...", "前往总坛...")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    data-testid={`btn-sect-inspect-${sect.sectId}`}
                    onClick={() => onInspectSect(sect.sectId)}
                    style={{ fontSize: 11, padding: "2px 8px" }}
                  >
                    {isCurrent
                      ? trSect(lang, "Inspecting", "Đang xem", "当前")
                      : trSect(lang, "Inspect", "Xem", "查看")}
                  </button>
                </div>
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}
