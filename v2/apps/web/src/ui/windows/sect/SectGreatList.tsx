/**
 * Great Sects warm-parchment card showcase matching v1 `05_sect.png`.
 *
 * Each card places a real painted mountain/landscape banner thumbnail (`112×64px`)
 * on the left beside underlined sect name + Hanzi, alignment · specialty · member count,
 * seat location, and a dark Rosewood CTA button.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { uiText, type UiLang } from "../../components/index.js";
import { GREAT_SECTS_CATALOG } from "./sect_helpers.js";

export interface SectGreatListProps {
  readonly activeSectId: string;
  readonly activeMemberCount: number;
  readonly onInspectSect: (sectId: string) => void;
  readonly maxVisible?: number;
  readonly onShowAll?: () => void;
  readonly lang: UiLang;
}

/** Renders v1-parity Great Sects parchment cards with real mountain landscape thumbnails. */
export function SectGreatList({
  activeSectId,
  activeMemberCount,
  onInspectSect,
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
          <img
            src="/assets/icons/ui/win_sect.png"
            alt=""
            width={15}
            height={15}
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "GREAT SECTS", "ĐẠI TÔNG MÔN")}
        </span>
        {hasMore && onShowAll !== undefined && (
          <button
            type="button"
            className="ttd-tooltip-link"
            style={{ fontSize: 11 }}
            onClick={onShowAll}
          >
            {uiText(lang, `View all ${GREAT_SECTS_CATALOG.length} ›`, `Xem tất cả ${GREAT_SECTS_CATALOG.length} ›`)}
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
        {uiText(
          lang,
          "Sects recruit only at their seat: travel there to ask to join.",
          "Tông môn chỉ thu nhận tại sơn môn: hãy đến tổng đàn để bái sư.",
        )}
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {entries.map((sect) => {
          const isCurrent = sect.sectId === activeSectId;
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
                border: isCurrent
                  ? "1.5px solid var(--ttd-brass-bright)"
                  : "1px solid var(--ttd-parchment-border)",
                backgroundColor: isCurrent
                  ? "var(--ttd-parchment-card)"
                  : "var(--ttd-parchment-recess)",
                boxShadow: "inset 0 1px 0 var(--ttd-parchment-light)",
              }}
            >
              {/* Left: Real painted mountain/landscape banner thumbnail (~110×58px) */}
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
                <img
                  src={sect.bannerUrl}
                  alt={sect.name}
                  style={{
                    width: "100%",
                    height: "100%",
                    objectFit: "cover",
                    display: "block",
                  }}
                />
              </div>

              {/* Right: Name + Hanzi, alignment · specialty · members, seat, dark Rosewood CTA */}
              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                <div
                  style={{
                    fontSize: 14,
                    fontWeight: 700,
                    color: "var(--ttd-ink-dark)",
                    textDecoration: "underline",
                    textDecorationColor: "var(--ttd-sepia-line)",
                    textUnderlineOffset: 2,
                    lineHeight: 1.2,
                  }}
                >
                  {sect.name}{" "}
                  <span style={{ fontWeight: 500, fontSize: 12.5, color: "var(--ttd-ink-muted)" }}>
                    {sect.hanzi}
                  </span>
                </div>
                <div style={{ fontSize: 11, color: "var(--ttd-ink-dark)" }}>
                  {uiText(lang, sect.alignmentEn, sect.alignmentVi)} ·{" "}
                  {uiText(lang, sect.specialtyEn, sect.specialtyVi)}
                  {isCurrent ? ` · ${activeMemberCount} ${uiText(lang, "members", "đệ tử")}` : ""}
                </div>
                <div
                  style={{
                    fontSize: 10.5,
                    color: "var(--ttd-ink-muted)",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                >
                  {uiText(lang, "seat", "sơn môn")} {sect.seatLabel}
                </div>
                <div style={{ marginTop: 2 }}>
                  <button
                    type="button"
                    onClick={() => onInspectSect(sect.sectId)}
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
                      cursor: "pointer",
                    }}
                  >
                    <img
                      src="/assets/icons/ui/sect_founded.png"
                      alt=""
                      width={13}
                      height={13}
                      style={{ objectFit: "contain" }}
                    />
                    {isCurrent
                      ? uiText(lang, "Inspecting seat", "Đang xem tổng đàn")
                      : uiText(lang, "Visit the seat...", "Tới xem tổng đàn...")}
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
