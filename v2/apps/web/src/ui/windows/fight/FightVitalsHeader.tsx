/**
 * Top vitals header bar (Side A / VS / Side B Health & Spiritual Power gauges)
 * extracted from `FightScreen.tsx` to keep `FightScreen.tsx <= 600` LOC.
 */

import type { CSSProperties } from "react";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import {
  SYM_ATK_ICON,
  SYM_DEF_ICON,
  elementIconUrl,
  realmIconUrl,
  realmLabel,
  type FighterTraySummary,
} from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

const VITALS_ROW_STYLE: CSSProperties = {
  height: 66,
  flexShrink: 0,
  display: "grid",
  gridTemplateColumns: "1fr 44px 1fr",
  alignItems: "center",
  gap: 8,
  padding: "4px 12px",
  backgroundColor: "var(--ttd-recess)",
  borderBottom: "1.5px solid var(--ttd-brass-bright)",
  zIndex: 19,
};

const VS_BADGE_STYLE: CSSProperties = {
  width: 38,
  height: 32,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  margin: "0 auto",
  borderRadius: 3,
  border: "1.5px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-heading)",
  fontWeight: 700,
  fontSize: "var(--ttd-text-small)",
  letterSpacing: "0.06em",
};

function VitalBar({
  label,
  cur,
  max,
  alignRight,
  fill,
}: {
  readonly label: string;
  readonly cur: number;
  readonly max: number;
  readonly alignRight?: boolean;
  readonly fill: string;
}) {
  const pct = Math.round(Math.min(1, Math.max(0, cur / Math.max(1, max))) * 100);
  return (
    <div style={{ position: "relative", height: 15, borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)", overflow: "hidden" }}>
      <div style={{ position: "absolute", top: 0, bottom: 0, left: alignRight ? undefined : 0, right: alignRight ? 0 : undefined, width: `${pct}%`, background: fill }} />
      <div style={{ position: "relative", height: "100%", display: "flex", alignItems: "center", justifyContent: alignRight ? "flex-end" : "flex-start", padding: "0 6px", fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-gold-text)", fontVariantNumeric: "tabular-nums", textShadow: "0 1px 3px var(--ttd-lacquer-deep), 0 0 2px var(--ttd-lacquer-deep)" }}>
        {label} {cur.toLocaleString()} / {max.toLocaleString()}
      </div>
    </div>
  );
}

function FighterHeader({
  side,
  name,
  realmIndex,
  element,
  stance,
  tray,
  isPlayer,
  lang,
}: {
  readonly side: "A" | "B";
  readonly name: string;
  readonly realmIndex: number;
  readonly element: string;
  readonly stance: string;
  readonly tray: FighterTraySummary;
  readonly isPlayer?: boolean;
  readonly lang: SupportedUiLocale;
}) {
  const right = side === "B";
  const rLabel = realmLabel(realmIndex, lang);
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0 }} data-testid={`fight-hud-${side.toLowerCase()}`}>
      <div style={{ display: "flex", alignItems: "center", flexDirection: right ? "row-reverse" : "row", gap: 6, minWidth: 0 }}>
        <img src={elementIconUrl(element)} alt={element} width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
        <img src={realmIconUrl(realmIndex)} alt={rLabel} title={rLabel} width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-small)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
          {name}{isPlayer ? ` ${trFight(lang, "(You)", "(Bạn)", "（己方）")}` : ""}
        </strong>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums", flexShrink: 0 }}>
          <img src={SYM_ATK_ICON} alt="" width={11} height={11} style={{ objectFit: "contain" }} />{tray.atkScore}
          <img src={SYM_DEF_ICON} alt="" width={11} height={11} style={{ objectFit: "contain", marginLeft: 3 }} />{tray.defScore}
        </span>
        <span
          style={{
            marginLeft: right ? 0 : "auto",
            marginRight: right ? "auto" : 0,
            fontSize: "var(--ttd-text-xs)",
            padding: "0 5px",
            border: "1px solid var(--ttd-brass-line)",
            borderRadius: 2,
            backgroundColor: "var(--ttd-lacquer-bg)",
            color: "var(--ttd-amber-wood)",
            textTransform: "uppercase",
            flexShrink: 0,
          }}
          data-testid={`fight-stance-${side.toLowerCase()}`}
        >
          {stance}
        </span>
      </div>
      <VitalBar
        label={trFight(lang, "Health", "Khí Huyết", "气血")}
        cur={tray.hpCur}
        max={tray.hpMax}
        alignRight={right}
        fill={right ? "linear-gradient(270deg, var(--ttd-cinnabar), var(--ttd-crimson-hover))" : "linear-gradient(90deg, var(--ttd-cinnabar), var(--ttd-crimson-hover))"}
      />
      <VitalBar
        label={trFight(lang, "Spiritual Power", "Linh Lực", "灵力")}
        cur={tray.qiCur}
        max={tray.qiMax}
        alignRight={right}
        fill={right ? "linear-gradient(270deg, var(--ttd-player-paper), var(--ttd-rarity-2))" : "linear-gradient(90deg, var(--ttd-player-paper), var(--ttd-rarity-2))"}
      />
    </div>
  );
}

export interface FightVitalsRowProps {
  readonly sideAName: string;
  readonly sideARealm: number;
  readonly sideAElement: string;
  readonly sideAStance: string;
  readonly trayA: FighterTraySummary;
  readonly isPlayerA?: boolean;
  readonly sideBName: string;
  readonly sideBRealm: number;
  readonly sideBElement: string;
  readonly sideBStance: string;
  readonly trayB: FighterTraySummary;
}

/** 3-column Side A / VS / Side B vitals strip. */
export function FightVitalsRow(props: FightVitalsRowProps) {
  const lang = useWindowLocale();
  return (
    <div style={VITALS_ROW_STYLE}>
      <FighterHeader side="A" name={props.sideAName} realmIndex={props.sideARealm} element={props.sideAElement} stance={props.sideAStance} tray={props.trayA} isPlayer={props.isPlayerA === true} lang={lang} />
      <div style={VS_BADGE_STYLE}>VS</div>
      <FighterHeader side="B" name={props.sideBName} realmIndex={props.sideBRealm} element={props.sideBElement} stance={props.sideBStance} tray={props.trayB} lang={lang} />
    </div>
  );
}
