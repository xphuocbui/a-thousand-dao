/**
 * Mirrored bottom dual combat dashboard matching v1 `26_combat.png` (`V06` P0-1, P0-4).
 *
 * Uses `flex: "1 1 0%"` (`1.08:1.0` ratio vs Duel Scroll arena -> `~419px` @1080p)
 * and wraps BOTH PlayerBay and FoeBay in `.ttd-kit-frame-board-fill` (`frame_board.png`
 * Greek-key meander 9-slice) housing `MiniFormationBoard` (`0.46`) + 3-row `FightTrayGrid` (`0.54`).
 */

import type { CSSProperties } from "react";
import { useWindowLocale } from "../../components/window_runtime.js";
import type { FighterTraySummary, MiniFormationPreview } from "./fight_dashboard_data.js";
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
  readonly onOpenFormationEditor: () => void;
}

const DECK_FLEX_STYLE: CSSProperties = {
  flex: "1 1 0%",
  minHeight: 168,
};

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
  onOpenFormationEditor,
}: FightBottomTraysProps) {
  const lang = useWindowLocale();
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
