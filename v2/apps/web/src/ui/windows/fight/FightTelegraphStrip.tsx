/**
 * Live Combat HUD Telegraph Strip (E12, E14, E15, E16).
 *
 * Compact Rosewood-and-Brass strip mounted beneath the Qi/Shield sub-row in `FightVitalsHeader`:
 * - E12: 1-HP Death-Refusal armed / shattered pip
 * - E14: Max-6-slot resource pips (7-Star Dipper SVG constellation, Empower reticle, counter fractions)
 * - E15: Dual stances & Wall/Fuse/Held-Rest/Silence pills (rhythm halo & unified badge live in `FightVitalsHeader`)
 * - E16: Parallel Indigo Soul Integrity bar with `min(HP%, Soul%)` parity notch & 5 Ward-Intent SVG glyphs
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import type {
  CounterTelegraphSlot,
  DipperTelegraphSlot,
  EmpowerTelegraphSlot,
  SideTelegraphState,
  WardIntentKind,
} from "./fight_hud_telegraphs.js";
import { trFight } from "./fight_l10n.js";

const DIPPER_POINTS: readonly (readonly [number, number])[] = [
  [3, 5], [9, 4], [15, 6], [21, 8], [27, 5], [33, 11], [26, 12],
];
const DIPPER_POLYLINE = DIPPER_POINTS.map(([x, y]) => `${x},${y}`).join(" ");

function DipperPill({ slot, sideKey, lang }: { readonly slot: DipperTelegraphSlot; readonly sideKey: "a" | "b"; readonly lang: SupportedUiLocale }) {
  const cls = ["ttd-tele-pill", "ttd-tele-dipper", slot.eastReady ? "ttd-tele-dipper--east" : "", slot.pulseGold ? "ttd-tele-pulse-gold" : "", slot.lost ? "ttd-tele-dipper--lost" : ""].filter(Boolean).join(" ");
  return (
    <span
      className={cls}
      data-testid={`fight-dipper-${sideKey}`}
      data-stars={slot.stars}
      data-pulse-gold={slot.pulseGold ? "true" : "false"}
      title={trFight(lang, `7-Star Dipper (${slot.stars}/7)`, `Thất Tinh Bắc Đẩu (${slot.stars}/7)`, `北斗七星（${slot.stars}/7）`)}
    >
      <svg className="ttd-tele-dipper-svg" viewBox="0 0 36 15" width={36} height={15} aria-hidden="true">
        <polyline className="ttd-tele-dipper-line" points={DIPPER_POLYLINE} fill="none" strokeWidth={1.1} />
        {DIPPER_POINTS.map(([cx, cy], i) => {
          const lit = i < slot.stars && !slot.lost;
          return (
            <circle key={i} cx={cx} cy={cy} r={lit ? 2.1 : 1.3} className={lit ? (i === 6 || slot.eastReady ? "ttd-tele-star--gold" : "ttd-tele-star--lit") : "ttd-tele-star--dim"} />
          );
        })}
      </svg>
      <span className="ttd-tele-num">{slot.stars}/7</span>
    </span>
  );
}

function EmpowerPill({ slot, sideKey, lang }: { readonly slot: EmpowerTelegraphSlot; readonly sideKey: "a" | "b"; readonly lang: SupportedUiLocale }) {
  return (
    <span className="ttd-tele-pill ttd-tele-empower ttd-tele-pulse-gold" data-testid={`fight-empower-${sideKey}`} title={slot.label}>
      <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={12} height={12} aria-hidden="true">
        <circle cx={7} cy={7} r={4.2} fill="none" stroke="currentColor" strokeWidth={1.3} />
        <line x1={1} y1={7} x2={4} y2={7} stroke="currentColor" strokeWidth={1.2} />
        <line x1={10} y1={7} x2={13} y2={7} stroke="currentColor" strokeWidth={1.2} />
        <line x1={7} y1={1} x2={7} y2={4} stroke="currentColor" strokeWidth={1.2} />
        <line x1={7} y1={10} x2={7} y2={13} stroke="currentColor" strokeWidth={1.2} />
        <circle cx={7} cy={7} r={1.3} fill="currentColor" />
      </svg>
      <span>{trFight(lang, "Empower", "Cường Hóa", "蓄势")}{slot.count > 1 ? ` ×${slot.count}` : ""}</span>
    </span>
  );
}

function CounterPill({ slot, sideKey }: { readonly slot: CounterTelegraphSlot; readonly sideKey: "a" | "b" }) {
  const pct = Math.min(100, Math.round((slot.cur / Math.max(1, slot.cap)) * 100));
  return (
    <span className={`ttd-tele-pill ttd-tele-counter${slot.pulseGold ? " ttd-tele-pulse-gold" : ""}`} data-testid={`fight-counter-${slot.id}-${sideKey}`} data-pulse-gold={slot.pulseGold ? "true" : "false"}>
      <span className="ttd-tele-num">{slot.cur}/{slot.cap} {slot.label}</span>
      <span className="ttd-tele-counter-track" aria-hidden="true">
        <span className="ttd-tele-counter-fill" style={{ width: `${pct}%` }} />
      </span>
    </span>
  );
}

function WardIntentGlyph({ intent }: { readonly intent: WardIntentKind }) {
  if (intent === "canopy") {
    return (
      <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={11} height={11} aria-hidden="true">
        <path d="M2 8 A5 5 0 0 1 12 8 Z" fill="none" stroke="currentColor" strokeWidth={1.4} />
        <polyline points="7,3 5.5,7.5 8.2,9 6.5,12.5" fill="none" stroke="currentColor" strokeWidth={1.2} />
      </svg>
    );
  }
  if (intent === "reflect") {
    return (
      <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={11} height={11} aria-hidden="true">
        <polyline points="5.5,2.5 2,7 5.5,11.5" fill="none" stroke="currentColor" strokeWidth={1.5} />
        <polyline points="8.5,2.5 12,7 8.5,11.5" fill="none" stroke="currentColor" strokeWidth={1.5} />
        <circle cx={7} cy={7} r={1.3} fill="currentColor" />
      </svg>
    );
  }
  if (intent === "reserved") {
    return (
      <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={11} height={11} aria-hidden="true">
        <rect x={2.5} y={2.5} width={9} height={9} fill="none" stroke="currentColor" strokeWidth={1.4} />
        <rect x={5} y={5} width={4} height={4} fill="currentColor" />
      </svg>
    );
  }
  if (intent === "drain") {
    return (
      <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={11} height={11} aria-hidden="true">
        <polygon points="7,1.5 11,8.5 7,12.5 3,8.5" fill="currentColor" />
      </svg>
    );
  }
  return (
    <svg className="ttd-tele-icon-svg" viewBox="0 0 14 14" width={11} height={11} aria-hidden="true">
      <polygon points="7,1.5 12,7 7,12.5 2,7" fill="none" stroke="currentColor" strokeWidth={1.4} />
      <circle cx={7} cy={7} r={1.6} fill="currentColor" />
    </svg>
  );
}

function wardIntentTag(intent: WardIntentKind, lang: SupportedUiLocale): string {
  if (intent === "canopy") return trFight(lang, "CANOPY", "TÁN", "华盖");
  if (intent === "reflect") return trFight(lang, "REFLECT", "PHẢN", "反震");
  if (intent === "reserved") return trFight(lang, "RESERVE", "GIỮ LINH", "留灵");
  if (intent === "drain") return trFight(lang, "DRAIN", "HÚT", "泄灵");
  return trFight(lang, "CAST", "KẾT THUẪN", "结盾");
}

export interface FightTelegraphStripProps {
  readonly side: "A" | "B";
  readonly telegraphs: SideTelegraphState;
  readonly colorblind?: boolean;
  readonly lang: SupportedUiLocale;
}

/** Compact E12/E14/E15/E16 live telegraph row + optional E16 Indigo Soul Integrity bar. */
export function FightTelegraphStrip({ side, telegraphs, colorblind = false, lang }: FightTelegraphStripProps) {
  const sideKey: "a" | "b" = side === "A" ? "a" : "b";
  const right = side === "B";
  const hasBadges =
    telegraphs.deathRefusal !== "none" ||
    telegraphs.stances.length > 0 ||
    telegraphs.modePills.length > 0 ||
    telegraphs.slots.length > 0 ||
    telegraphs.wardIntents.length > 0;
  if (!telegraphs.soul.visible && !hasBadges) return null;

  const soulPct = Math.round(telegraphs.soul.ratio * 100);
  const parityPct = (telegraphs.soul.parityRatio * 100).toFixed(1);

  return (
    <div
      className={`ttd-tele-strip${right ? " ttd-tele-strip--right" : ""}${colorblind ? " ttd-tele-strip--cb" : ""}`}
      data-testid={`fight-telegraphs-${sideKey}`}
      data-colorblind={colorblind ? "true" : "false"}
      data-rhythm={telegraphs.rhythm}
    >
      {telegraphs.soul.visible && (
        <div className="ttd-tele-soul-bar" data-testid={`fight-soul-bar-${sideKey}`}>
          <div className="ttd-tele-soul-fill" style={{ left: right ? undefined : 0, right: right ? 0 : undefined, width: `${soulPct}%` }} />
          <div className="ttd-tele-soul-parity" data-testid={`fight-soul-parity-${sideKey}`} style={{ left: right ? undefined : `${parityPct}%`, right: right ? `${parityPct}%` : undefined }} aria-hidden="true" />
          <div className="ttd-tele-soul-text" style={{ justifyContent: right ? "flex-end" : "flex-start" }}>
            {trFight(lang, "Soul", "Thần Thức", "神识")} {soulPct}%
          </div>
        </div>
      )}

      {hasBadges && (
        <div className={`ttd-tele-row${right ? " ttd-tele-row--right" : ""}`}>
          {telegraphs.deathRefusal !== "none" && (
            <span
              className={`ttd-tele-pill ttd-tele-refusal ttd-tele-refusal--${telegraphs.deathRefusal}`}
              data-testid={`fight-death-refusal-${sideKey}`}
              data-state={telegraphs.deathRefusal}
              title={telegraphs.deathRefusalSource || trFight(lang, "1-HP Death Refusal", "Kháng Tử 1 HP", "一血抗死")}
            >
              {telegraphs.deathRefusal === "armed" ? trFight(lang, "1 HP", "1 HP", "1血") : trFight(lang, "1 HP ×", "1 HP ×", "1血×")}
            </span>
          )}

          {telegraphs.stances.length > 0 && (
            <span className="ttd-tele-pill ttd-tele-stance" data-testid={`fight-stances-${sideKey}`}>
              {telegraphs.stances.join(" · ")}
            </span>
          )}

          {telegraphs.modePills.map((pill) => (
            <span key={pill.id} className={`ttd-tele-pill ttd-tele-mode--${pill.id}`} data-testid={`fight-mode-${pill.id}-${sideKey}`}>
              {pill.label}
            </span>
          ))}

          {telegraphs.slots.map((slot) =>
            slot.kind === "dipper" ? (
              <DipperPill key={slot.key} slot={slot} sideKey={sideKey} lang={lang} />
            ) : slot.kind === "empower" ? (
              <EmpowerPill key={slot.key} slot={slot} sideKey={sideKey} lang={lang} />
            ) : (
              <CounterPill key={slot.key} slot={slot} sideKey={sideKey} />
            ),
          )}

          {telegraphs.wardIntents.length > 0 && (
            <span className="ttd-tele-ward-group" data-testid={`fight-ward-intent-${sideKey}`}>
              {telegraphs.wardIntents.map((intent) => (
                <span key={intent} className={`ttd-tele-pill ttd-tele-ward--${intent}`} data-intent={intent}>
                  <WardIntentGlyph intent={intent} />
                  <span>{wardIntentTag(intent, lang)}</span>
                </span>
              ))}
            </span>
          )}
        </div>
      )}
    </div>
  );
}
