/**
 * Clean rogue-cultivator (`tán tu`) overview extracted from `sect/route.tsx` (`V11`).
 *
 * Matches v1 `08_sect.png` 1:1: renders ONLY the loose-cultivator header row,
 * slim `Sect here` status strip (plus a 1-click join card while standing at a seat or branch hall), and 7 hydrated Great Sects cards — with ZERO
 * stray inline `MEMBER ROSTER`, ZERO 4-KPI strip, and ZERO joined-sect tabs.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { SectView } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { SectGreatList } from "./SectGreatList.js";
import { SectSeatJoinCard } from "./SectJoinPanel.js";
import { trSect, type GreatSectCatalogEntry } from "./sect_helpers.js";

export interface SectRogueViewProps {
  readonly activeSectId: string;
  readonly activeMemberCount: number;
  readonly liveSects: Readonly<Record<string, SectView>>;
  readonly catalog: readonly GreatSectCatalogEntry[];
  readonly playerLocationId: string | null;
  readonly localSectName: string | null;
  readonly otherLocalSectNames?: readonly string[];
  /** Live view of the sect whose seat or branch hall the player stands at (`T-066`). */
  readonly seatedSect?: SectView | null;
  readonly onJoinSeatedSect?: (sectId: string) => void;
  readonly busy: boolean;
  readonly locked?: boolean;
  readonly lang: UiLang;
  readonly onInspectSect: (sectId: string) => void;
  readonly onTravelToSeat: (hqPlaceId: string, sectName: string) => void;
}

/** Loose-cultivator Sect overview matching v1 `sect_window.gd:530-635`. */
export function SectRogueView({
  activeSectId,
  activeMemberCount,
  liveSects,
  catalog,
  playerLocationId,
  localSectName,
  otherLocalSectNames = [],
  seatedSect = null,
  onJoinSeatedSect,
  busy,
  locked = false,
  lang,
  onInspectSect,
  onTravelToSeat,
}: SectRogueViewProps) {
  const hereSectText = localSectName ?? trSect(lang, "none", "không có", "无");
  const othersText =
    otherLocalSectNames.length > 0
      ? otherLocalSectNames.join(", ")
      : trSect(lang, "none", "không có", "无");

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="sect-rogue-view">
      {/* Paper-toned header_meta_bar matching v1 sect_window.gd:530-534 */}
      <div
        data-testid="sect-rogue-banner"
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 10,
          flexWrap: "wrap",
          padding: "6px 10px",
          backgroundColor: "var(--ttd-parchment-card)",
          borderBottom: "1px solid var(--ttd-sepia-line)",
        }}
      >
        <h2
          data-testid="sect-name"
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-heading)",
            fontWeight: 700,
            color: "var(--ttd-ink-dark)",
            lineHeight: 1.15,
          }}
        >
          {trSect(lang, "Rogue cultivator (tán tu)", "Tán tu (chưa nhập tông)", "散修（无门无派）")}
        </h2>
        <span
          data-testid="sect-membership-badge"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            padding: "3px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-ink-dark)",
          }}
        >
          <img src="/assets/icons/ui/win_sect.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {trSect(lang, "You belong to no sect (tán tu).", "Bạn chưa thuộc tông môn nào (tán tu).", "你尚未拜入任何宗门（散修）。")}
        </span>
      </div>

      {/* Slim recessed LooseStatusBanner matching v1 sect_window.gd:626-635 */}
      <div
        data-testid="sect-loose-status-strip"
        style={{
          padding: "4px 10px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-line)",
          backgroundColor: "var(--ttd-parchment-well)",
          fontSize: "var(--ttd-text-small)",
          color: "var(--ttd-ink-dark)",
        }}
      >
        {trSect(
          lang,
          `Sect here: ${hereSectText} · Other sects here: ${othersText}`,
          `Tông môn tại đây: ${hereSectText} · Tông môn khác tại đây: ${othersText}`,
          `此地宗门：${hereSectText} · 此地他宗：${othersText}`,
        )}
      </div>

      {seatedSect !== null && onJoinSeatedSect !== undefined && (
        <SectSeatJoinCard sect={seatedSect} disabled={busy || locked} lang={lang} onJoin={onJoinSeatedSect} />
      )}

      <div className="ttd-v1-ground" style={{ padding: 4, borderRadius: 2 }}>
        <SectGreatList
          activeSectId={activeSectId}
          activeMemberCount={activeMemberCount}
          liveSects={liveSects}
          catalog={catalog}
          playerLocationId={playerLocationId}
          busy={busy}
          locked={locked}
          rogueMode={false}
          highlightCurrent={false}
          onInspectSect={onInspectSect}
          onTravelToSeat={onTravelToSeat}
          lang={lang}
        />
      </div>
    </div>
  );
}
