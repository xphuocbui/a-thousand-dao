/**
 * Single virtualized directory row for the Song-Ming Character Finder (`character_finder`).
 *
 * Displays painted portrait (`resolvePortraitUrl`), realm badge, sect badge, age/stage,
 * power rating, and quick Watch (`observer_watch`) / Inspect / Interact actions.
 */

import type { CharacterFinderRowDto } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";

export interface FinderRowProps {
  readonly row: CharacterFinderRowDto;
  readonly lang: UiLang;
  readonly watched: boolean;
  readonly onToggleWatch: (personId: string) => void;
}

/** Compact painted directory row tuned for smooth 60 FPS virtualization over 6,000+ NPCs. */
export function FinderRow({
  row,
  lang,
  watched,
  onToggleWatch,
}: FinderRowProps) {
  const portrait = resolvePortraitUrl({
    person_id: row.person_id,
    name: row.name,
    age: row.age,
    realm_index: row.realm_index,
    sect_id: row.sect_id,
    sect_name: row.sect_name,
  });

  return (
    <div
      data-testid={`finder-row-${row.person_id}`}
      style={{
        width: "100%",
        height: 52,
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "4px 8px",
        borderBottom: "1px solid var(--ttd-parchment-border)",
        backgroundColor: watched ? "var(--ttd-parchment-light)" : "transparent",
        color: "var(--ttd-ink-dark)",
        fontSize: "var(--ttd-text-compact)",
        fontVariantNumeric: "tabular-nums",
        boxSizing: "border-box",
      }}
    >
      <button
        type="button"
        onClick={() => navigateToWindow("character", row.person_id)}
        style={{
          flex: 1,
          minWidth: 0,
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: 0,
          border: "none",
          background: "transparent",
          textAlign: "left",
          cursor: "pointer",
          color: "var(--ttd-ink-dark)",
          fontFamily: "var(--ttd-font-body)",
        }}
      >
        <span
          style={{
            position: "relative",
            width: 36,
            height: 36,
            borderRadius: "50%",
            overflow: "hidden",
            flexShrink: 0,
            border: `1.5px solid ${row.alive ? "var(--ttd-brass-line)" : "var(--ttd-cinnabar-light)"}`,
            backgroundColor: "var(--ttd-lacquer-deep)",
            opacity: row.alive ? 1 : 0.65,
          }}
        >
          <img
            src={portrait}
            alt={row.name}
            width={36}
            height={36}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
        </span>

        <span style={{ flex: 1, minWidth: 0 }}>
          <span style={{ display: "flex", alignItems: "center", gap: 5, minWidth: 0 }}>
            <strong
              style={{
                color: row.alive ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {row.name}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {row.person_id}
            </span>
            {!row.alive && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-cinnabar-light)", color: "var(--ttd-cinnabar-light)" }}>
                {uiText(lang, "Fallen", "Đã mất")}
              </span>
            )}
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 1 }}>
            <img src="/assets/icons/ui/badge_cat_realm.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain" }} />
            {formatRealm(row.realm_index, lang)} · {row.age}y
            {row.sect_name !== null && (
              <>
                {" · "}
                <img src="/assets/icons/hud/res_sect.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain" }} />
                {row.sect_name}
              </>
            )}
          </span>
        </span>

        <span style={{ minWidth: 44, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 700, fontSize: "var(--ttd-text-small)" }}>
          {row.rating !== null ? formatNum(row.rating, 0) : "—"}
        </span>
      </button>

      <div style={{ display: "flex", gap: 4, flexShrink: 0 }}>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${watched ? "ttd-btn-active" : ""}`}
          title={uiText(lang, "Toggle Watchlist", "Theo dõi")}
          onClick={() => onToggleWatch(row.person_id)}
          style={{ padding: "3px 6px" }}
        >
          <img
            src={watched ? "/assets/icons/ui/badge_watch_star_double.png" : "/assets/icons/ui/badge_watch_star.png"}
            alt={uiText(lang, "Watch", "Theo dõi")}
            width={13}
            height={13}
            style={{ objectFit: "contain", display: "block" }}
          />
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          title={uiText(lang, "Social ties", "Nhân duyên")}
          onClick={() => navigateToWindow("relationships", row.person_id)}
          style={{ padding: "3px 6px" }}
        >
          <img
            src="/assets/icons/ui/bubble_people.png"
            alt={uiText(lang, "Interact", "Giao hảo")}
            width={13}
            height={13}
            style={{ objectFit: "contain", display: "block" }}
          />
        </button>
      </div>
    </div>
  );
}
