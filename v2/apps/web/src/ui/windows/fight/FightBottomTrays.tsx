/**
 * Mirrored bottom dual combat dashboard matching v1 `26_combat.png` (`V06` P0-1, P0-4).
 *
 * Uses `flex: "1 1 0%"` (`1.08:1.0` ratio vs Duel Scroll arena -> `~419px` @1080p)
 * and wraps BOTH PlayerBay and FoeBay in `.ttd-kit-frame-board-fill` (`frame_board.png`
 * Greek-key meander 9-slice) housing `MiniFormationBoard` (`0.46`) + 3-row `FightTrayGrid` (`0.54`).
 */

import type { CSSProperties } from "react";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import {
  SYM_FORMATION_ICON,
  artIconUrl,
  type FighterTraySummary,
  type MiniFormationPreview,
} from "./fight_dashboard_data.js";
import { buildFormationDisplayNodes } from "./fight_formation_data.js";
import { trFight } from "./fight_l10n.js";
import { FightTrayGrid } from "./FightTrayGrid.js";
import { MiniFormationBoard } from "./MiniFormationBoard.js";

export interface FightBottomTraysProps {
  readonly sideAName: string;
  readonly sideBName: string;
  readonly trayA: FighterTraySummary;
  readonly trayB: FighterTraySummary;
  readonly formationA: MiniFormationPreview;
  readonly formationB: MiniFormationPreview;
  readonly qiLowA: boolean;
  readonly qiLowB: boolean;
  readonly showFormationDiagram?: boolean;
  readonly onOpenFormationEditor: () => void;
}

const DECK_FLEX_STYLE: CSSProperties = {
  flex: "1 1 0%",
  minHeight: 168,
};

function CompactArtsBar({
  preview,
  side,
  lang,
  onEdit,
}: {
  readonly preview: MiniFormationPreview;
  readonly side: "A" | "B";
  readonly lang: SupportedUiLocale;
  readonly onEdit?: () => void;
}) {
  const nodes = buildFormationDisplayNodes(preview, side);
  return (
    <div
      className={`ttd-fight-compact-arts${side === "B" ? " ttd-fight-compact-arts--right" : ""}`}
      data-testid={`fight-compact-arts-${side.toLowerCase()}`}
    >
      <div className="ttd-fight-compact-arts-list">
        {nodes.length === 0 ? (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {preview.badgeText}
          </span>
        ) : (
          nodes.map((node) => (
            <div
              key={node.id}
              className={`ttd-fight-compact-art-slot${node.locked ? " ttd-fight-compact-art-slot--locked" : ""}`}
              aria-label={node.artName ?? node.label}
            >
              {node.artId ? (
                <img
                  src={artIconUrl(node.artId)}
                  alt={node.artName ?? node.label}
                  onError={(ev) => {
                    if (ev.currentTarget.dataset["fallbackApplied"]) return;
                    ev.currentTarget.dataset["fallbackApplied"] = "1";
                    ev.currentTarget.src = SYM_FORMATION_ICON;
                  }}
                />
              ) : (
                <span>{node.label}</span>
              )}
            </div>
          ))
        )}
      </div>
      {onEdit !== undefined && (
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ padding: "2px 7px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
          onClick={onEdit}
          data-testid="btn-fight-formation"
        >
          {trFight(lang, "Edit", "Sửa", "编辑")}
        </button>
      )}
    </div>
  );
}

/** Dual `BoardPanel` bottom combat dashboard mirroring v1 `26_combat.png`. */
export function FightBottomTrays({
  sideAName,
  sideBName,
  trayA,
  trayB,
  formationA,
  formationB,
  qiLowA,
  qiLowB,
  showFormationDiagram = true,
  onOpenFormationEditor,
}: FightBottomTraysProps) {
  const lang = useWindowLocale();
  if (!showFormationDiagram) {
    return (
      <section
        className="ttd-fight-deck"
        aria-label={trFight(lang, "Compact combat arts and trays", "Thanh chiêu thức và khay chiến đấu", "精简术法与斗法栏")}
        data-testid="fight-bottom-trays"
      >
        <div className="ttd-kit-frame-board-fill ttd-fight-bay" data-testid="fight-bay-a">
          <CompactArtsBar preview={formationA} side="A" lang={lang} onEdit={onOpenFormationEditor} />
          <FightTrayGrid side="A" tray={trayA} lang={lang} />
        </div>
        <div className="ttd-kit-frame-board-fill ttd-fight-bay" data-testid="fight-bay-b">
          <CompactArtsBar preview={formationB} side="B" lang={lang} />
          <FightTrayGrid side="B" tray={trayB} lang={lang} />
        </div>
      </section>
    );
  }
  return (
    <section
      className="ttd-fight-deck"
      style={DECK_FLEX_STYLE}
      aria-label={trFight(lang, "Combat formations and trays", "Trận đồ và khay chiến đấu", "阵图与斗法栏")}
      data-testid="fight-bottom-trays"
    >
      {/* Left Bay (Player / Side A): Formation Board + 3-row LowerTrays inside frame_board */}
      <div className="ttd-kit-frame-board-fill ttd-fight-bay" data-testid="fight-bay-a">
        <MiniFormationBoard
          preview={formationA}
          ownerName={sideAName}
          side="A"
          qiLow={qiLowA}
          lang={lang}
          onClick={onOpenFormationEditor}
        />
        <FightTrayGrid side="A" tray={trayA} lang={lang} />
      </div>

      {/* Right Bay (Foe / Side B, mirrored): 3-row LowerTrays + Formation Board inside frame_board */}
      <div className="ttd-kit-frame-board-fill ttd-fight-bay" data-testid="fight-bay-b">
        <FightTrayGrid side="B" tray={trayB} lang={lang} />
        <MiniFormationBoard
          preview={formationB}
          ownerName={sideBName}
          side="B"
          qiLow={qiLowB}
          lang={lang}
        />
      </div>
    </section>
  );
}
