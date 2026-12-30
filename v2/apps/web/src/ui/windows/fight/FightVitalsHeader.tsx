/**
 * Top vitals header bar matching v1 `26_combat.png` (`V06` P1-5, `W21-06-04`, `W21-06-11`):
 * - Natural `~98-110px` height (`UnitInfoScrim`, centered `44x34` `VS` plaque)
 * - `26x26` `crest_socket_realm.png` around realm emblem + colored fighter name + element emblem
 * - Transparent running dealt/mitigated tooltips with high-contrast `<InlineSymbol>` sockets
 * - `22px` crimson Health bar with trailing damage-lag gold bar, quarter notches & contrast scrim
 * - `16px` Sub-bars row: Spiritual Power (with hatched reserved-Qi share) + concurrent Ward & Body shield bars
 */

import { useMemo, useRef, useState } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import { FighterCardView, type ExtendedFighterLookDto } from "./FighterCardView.js";
import { FighterDossierPortal } from "./FighterDossierPortal.js";
import {
  elementIconUrl,
  realmIconUrl,
  realmLabel,
  type FighterTraySummary,
} from "./fight_dashboard_data.js";
import { FightTelegraphStrip } from "./FightTelegraphStrip.js";
import {
  computeSideTelegraphs,
  type SideTelegraphState,
} from "./fight_hud_telegraphs.js";
import { trFight } from "./fight_l10n.js";

function HealthBar({
  side,
  label,
  cur,
  max,
  lagPct,
  thresholdNotches,
  alignRight,
}: {
  readonly side: "A" | "B";
  readonly label: string;
  readonly cur: number;
  readonly max: number;
  readonly lagPct: number;
  readonly thresholdNotches?: readonly number[] | undefined;
  readonly alignRight?: boolean;
}) {
  const pct = Math.round(Math.min(1, Math.max(0, cur / Math.max(1, max))) * 100);
  const clampedLag = Math.min(100, Math.max(pct, lagPct));
  const sideKey = side.toLowerCase();
  return (
    <div className="ttd-fight-hp-bar">
      {clampedLag > pct && (
        <div
          className="ttd-fight-hp-lag"
          style={{ left: alignRight ? undefined : 0, right: alignRight ? 0 : undefined, width: `${clampedLag}%` }}
        />
      )}
      <div
        className="ttd-fight-hp-fill"
        style={{ left: alignRight ? undefined : 0, right: alignRight ? 0 : undefined, width: `${pct}%` }}
      />
      <div
        className={`ttd-fight-hp-text-scrim ${alignRight ? "ttd-fight-hp-text-scrim-right" : ""}`}
        aria-hidden="true"
      />
      <div className="ttd-fight-bar-notches" aria-hidden="true" />
      {thresholdNotches?.map((v) => {
        const notchPct = Math.round(v * 100);
        return (
          <div
            key={notchPct}
            className="ttd-fight-hp-threshold-notch"
            data-testid={`fight-hp-notch-${sideKey}-${notchPct}`}
            style={{
              left: alignRight ? undefined : `${notchPct}%`,
              right: alignRight ? `${notchPct}%` : undefined,
            }}
            aria-hidden="true"
          />
        );
      })}
      <div className="ttd-fight-bar-text" style={{ justifyContent: alignRight ? "flex-end" : "flex-start" }}>
        {label} {cur.toLocaleString()} / {max.toLocaleString()}
      </div>
    </div>
  );
}

function SubBar({
  label,
  cur,
  max,
  alignRight,
  fillClass,
  flex,
  reservedShare = 0,
  testId,
}: {
  readonly label: string;
  readonly cur: number;
  readonly max: number;
  readonly alignRight?: boolean;
  readonly fillClass: string;
  readonly flex: number;
  readonly reservedShare?: number;
  readonly testId?: string;
}) {
  const pct = max > 0 ? Math.round(Math.min(1, Math.max(0, cur / Math.max(1, max))) * 100) : 0;
  const resPct = Math.round(Math.min(0.95, Math.max(0, reservedShare)) * 100);
  return (
    <div className="ttd-fight-sub-bar" style={{ flex }} data-testid={testId}>
      <div
        className={fillClass}
        style={{ left: alignRight ? undefined : 0, right: alignRight ? 0 : undefined, width: `${pct}%` }}
      />
      {resPct > 0 && (
        <div
          className={`ttd-fight-qi-reserved-hatch ${alignRight ? "ttd-fight-qi-reserved-hatch-left" : ""}`}
          style={{
            left: alignRight ? 0 : undefined,
            right: alignRight ? undefined : 0,
            width: `${resPct}%`,
          }}
          data-testid="fight-qi-reserved-hatch"
          aria-hidden="true"
        />
      )}
      <div className="ttd-fight-bar-text" style={{ justifyContent: alignRight ? "flex-end" : "flex-start" }}>
        {label} {cur.toLocaleString()} / {max.toLocaleString()}
      </div>
    </div>
  );
}

function SmallPortraitFrame({ side, name, portraitUrl, defeated, onHover }: {
  readonly side: "A" | "B"; readonly name: string; readonly portraitUrl: string; readonly defeated: boolean;
  readonly onHover: (hovered: boolean) => void;
}) {
  return (
    <div className={`ttd-fight-small-portrait${defeated ? " ttd-fight-small-portrait--defeated" : ""}`} data-testid={side === "A" ? "fight-small-portrait-a" : "fight-small-portrait-b"} style={{ cursor: "help" }} onMouseEnter={() => onHover(true)} onMouseLeave={() => onHover(false)}>
      <img src={portraitUrl} alt={name} decoding="sync" />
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
  qiReserveShare,
  isPlayer,
  portraitUrl,
  isLiving,
  defeated,
  look,
  formationLabel,
  observedArts,
  telegraphs,
  colorblind,
  lang,
}: {
  readonly side: "A" | "B";
  readonly name: string;
  readonly realmIndex: number;
  readonly element: string;
  readonly stance: string;
  readonly tray: FighterTraySummary;
  readonly qiReserveShare: number;
  readonly isPlayer?: boolean;
  readonly portraitUrl?: string | null;
  readonly isLiving?: boolean;
  readonly defeated?: boolean;
  readonly look?: ExtendedFighterLookDto | null;
  readonly formationLabel?: string;
  readonly observedArts?: readonly string[];
  readonly telegraphs?: SideTelegraphState | undefined;
  readonly colorblind?: boolean | undefined;
  readonly lang: SupportedUiLocale;
}) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const [dossierHovered, setDossierHovered] = useState(false);
  const dossierAnchorRef = useRef<HTMLDivElement | null>(null);
  const right = side === "B";
  const rLabel = realmLabel(realmIndex, lang);
  const hasWardShield = tray.wardShieldMax > 0 || tray.wardShieldCur > 0;
  const hasBodyShield = tray.bodyShieldMax > 0 || tray.bodyShieldCur > 0;
  const activeShieldCount = (hasWardShield ? 1 : 0) + (hasBodyShield ? 1 : 0);

  const realmTipProps = createTooltipTriggerProps(
    {
      entityKey: `ui:fight:realm:${side}:${realmIndex}`,
      inlineFallback: buildInlineTooltip(
        `ui:fight:realm:${side}:${realmIndex}`,
        rLabel,
        trFight(lang, `${name}'s cultivation realm.`, `Cảnh giới tu vi của ${name}.`, `${name} 的修为境界。`),
      ),
    },
    activeTipKey,
  );
  const dealtTipProps = createTooltipTriggerProps(
    {
      entityKey: `ui:fight:dealt:${side}`,
      inlineFallback: buildInlineTooltip(
        `ui:fight:dealt:${side}`,
        trFight(lang, "Damage Dealt So Far", "Sát Thương Đã Gây", "当前已造成伤害"),
        trFight(
          lang,
          `${tray.atkScore.toLocaleString()} post-mitigation damage dealt across ${tray.hitsDealt} hits so far.`,
          `Đã gây ${tray.atkScore.toLocaleString()} sát thương sau giảm trừ qua ${tray.hitsDealt} đòn đánh.`,
          `目前已通过 ${tray.hitsDealt} 次命中造成 ${tray.atkScore.toLocaleString()} 点实际伤害。`,
        ),
        trFight(lang, "Running Counter", "Thống Kê Tạm Tính", "实时累计"),
      ),
    },
    activeTipKey,
  );
  const mitigatedTipProps = createTooltipTriggerProps(
    {
      entityKey: `ui:fight:mitigated:${side}`,
      inlineFallback: buildInlineTooltip(
        `ui:fight:mitigated:${side}`,
        trFight(lang, "Mitigated & Ward Soak", "Giảm Trừ & Hộ Thuẫn Hấp Thụ", "减伤与护盾吸收"),
        trFight(
          lang,
          `${tray.defScore.toLocaleString()} incoming damage prevented by defense and shields so far.`,
          `Đã giảm trừ hoặc hấp thụ ${tray.defScore.toLocaleString()} sát thương nhận vào tới hiện tại.`,
          `目前已通过防御与护盾抵消 ${tray.defScore.toLocaleString()} 点承受伤害。`,
        ),
        trFight(lang, "Running Counter", "Thống Kê Tạm Tính", "实时累计"),
      ),
    },
    activeTipKey,
  );

  const qiBar = (
    <SubBar
      label={trFight(lang, "Spiritual Power", "Linh Lực", "灵力")}
      cur={tray.qiCur}
      max={tray.qiMax}
      alignRight={right}
      fillClass="ttd-fight-qi-fill"
      flex={activeShieldCount === 2 ? 1.1 : activeShieldCount === 1 ? 1.15 : 1}
      reservedShare={qiReserveShare}
      testId={`fight-qi-bar-${side.toLowerCase()}`}
    />
  );
  const wardShieldBar = hasWardShield ? (
    <SubBar
      label={trFight(lang, "Ward shield", "Hộ thuẫn linh", "灵盾")}
      cur={tray.wardShieldCur}
      max={Math.max(tray.wardShieldMax, tray.wardShieldCur)}
      alignRight={right}
      fillClass="ttd-fight-ward-shield-fill"
      flex={activeShieldCount === 2 ? 0.72 : 0.85}
      testId={`fight-ward-shield-bar-${side.toLowerCase()}`}
    />
  ) : null;
  const bodyShieldBar = hasBodyShield ? (
    <SubBar
      label={trFight(lang, "Body shield", "Hộ thể thuẫn", "护体盾")}
      cur={tray.bodyShieldCur}
      max={Math.max(tray.bodyShieldMax, tray.bodyShieldCur)}
      alignRight={right}
      fillClass="ttd-fight-body-shield-fill"
      flex={activeShieldCount === 2 ? 0.72 : 0.85}
      testId={`fight-body-shield-bar-${side.toLowerCase()}`}
    />
  ) : null;

  const showPortrait = isLiving === true && typeof portraitUrl === "string" && portraitUrl.trim().length > 0;
  const portraitNode = showPortrait ? (
    <SmallPortraitFrame
      side={side}
      name={name}
      portraitUrl={portraitUrl}
      defeated={defeated === true}
      onHover={setDossierHovered}
    />
  ) : null;

  const rawRhythm = telegraphs !== undefined ? telegraphs.rhythm : stance;
  const normRhythm = rawRhythm.trim().toLowerCase();
  const headerRhythmKind: "composed" | "pressing" | "neutral" | "other" =
    normRhythm === "composed" ? "composed" : normRhythm === "pressing" ? "pressing" : normRhythm === "neutral" || normRhythm.length === 0 ? "neutral" : "other";
  const headerRhythmLabel =
    headerRhythmKind === "composed"
      ? trFight(lang, "Composed", "Tĩnh Định", "静定")
      : headerRhythmKind === "pressing"
        ? trFight(lang, "Pressing", "Áp Bức", "紧逼")
        : headerRhythmKind === "neutral"
          ? trFight(lang, "Neutral", "Trung Hòa", "平和")
          : rawRhythm.charAt(0).toUpperCase() + rawRhythm.slice(1);
  const rhythmToneClass = headerRhythmKind === "composed" || headerRhythmKind === "pressing" ? `ttd-tele-rhythm--${headerRhythmKind}` : undefined;

  const scrimClass = [
    "ttd-fight-unit-scrim",
    headerRhythmKind === "composed" ? "ttd-fight-unit-scrim--composed" : "",
    headerRhythmKind === "pressing" ? "ttd-fight-unit-scrim--pressing" : "",
    colorblind === true ? "ttd-fight-unit-scrim--cb" : "",
  ]
    .filter(Boolean)
    .join(" ");

  const unitScrim = (
    <div ref={dossierAnchorRef} className={scrimClass} style={{ position: "relative" }} data-testid={`fight-hud-${side.toLowerCase()}`}>
      <div style={{ display: "flex", alignItems: "center", flexDirection: right ? "row-reverse" : "row", gap: 7, minWidth: 0 }}>
        <span
          className="ttd-kit-crest-socket"
          tabIndex={0}
          style={{ width: 26, height: 26, padding: 3, flexShrink: 0 }}
          {...realmTipProps}
        >
          <img src={realmIconUrl(realmIndex)} alt={rLabel} width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>

        <strong
          tabIndex={0}
          data-testid={`fight-dossier-trigger-${side.toLowerCase()}`}
          className="ttd-heading-on-wood"
          onMouseEnter={() => setDossierHovered(true)}
          onMouseLeave={() => setDossierHovered(false)}
          onFocus={() => setDossierHovered(true)}
          onBlur={() => setDossierHovered(false)}
          style={{
            color: side === "A" ? "var(--ttd-player-wood)" : "var(--ttd-foe-wood)",
            fontSize: "var(--ttd-text-body)",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
            cursor: "help",
          }}
        >
          {name}{isPlayer ? ` ${trFight(lang, "(You)", "(Bạn)", "（己方）")}` : ""}
        </strong>

        <img src={elementIconUrl(element)} alt={element} width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />

        <span style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone)", fontVariantNumeric: "tabular-nums", flexShrink: 0 }}>
          <span
            tabIndex={0}
            style={{ display: "inline-flex", alignItems: "center", gap: 3, cursor: "help" }}
            data-testid={`fight-counter-dealt-${side.toLowerCase()}`}
            {...dealtTipProps}
          >
            <span className="ttd-fight-stat-icon"><InlineSymbol id="sym_atk" size={14} /></span>
            <span>{tray.atkScore}</span>
          </span>
          <span
            tabIndex={0}
            style={{ display: "inline-flex", alignItems: "center", gap: 3, cursor: "help" }}
            data-testid={`fight-counter-mitigated-${side.toLowerCase()}`}
            {...mitigatedTipProps}
          >
            <span className="ttd-fight-stat-icon"><InlineSymbol id="sym_def" size={14} /></span>
            <span>{tray.defScore}</span>
          </span>
        </span>

        <span
          className={rhythmToneClass}
          style={{
            marginLeft: right ? 0 : "auto",
            marginRight: right ? "auto" : 0,
            fontSize: "var(--ttd-text-xs)",
            padding: "2px 8px",
            borderWidth: 1,
            borderStyle: "solid",
            ...(rhythmToneClass === undefined ? { borderColor: "var(--ttd-brass-line)", color: "var(--ttd-gold-text)" } : {}),
            borderRadius: 2,
            backgroundColor: "var(--ttd-recess)",
            fontWeight: 600,
            flexShrink: 0,
          }}
          data-testid={`fight-stance-${side.toLowerCase()}`}
          data-rhythm={headerRhythmKind === "other" ? normRhythm : headerRhythmKind}
        >
          {headerRhythmLabel}
        </span>
      </div>

      <HealthBar
        side={side}
        label={trFight(lang, "Health", "Khí Huyết", "气血")}
        cur={tray.hpCur}
        max={tray.hpMax}
        lagPct={tray.hpLagPct}
        thresholdNotches={telegraphs?.thresholdNotches}
        alignRight={right}
      />

      <div className="ttd-fight-sub-row">
        {right ? (
          <>
            {wardShieldBar}
            {bodyShieldBar}
            {qiBar}
          </>
        ) : (
          <>
            {qiBar}
            {bodyShieldBar}
            {wardShieldBar}
          </>
        )}
      </div>

      {telegraphs !== undefined && (
        <FightTelegraphStrip
          side={side}
          telegraphs={telegraphs}
          colorblind={colorblind === true}
          lang={lang}
        />
      )}

      {dossierHovered && (
        <FighterDossierPortal side={side} anchorRef={dossierAnchorRef}>
          <FighterCardView
            side={side} look={look ?? null} name={name} realmIndex={realmIndex} element={element}
            portraitUrl={portraitUrl ?? null} tray={tray} qiReserveShare={qiReserveShare}
            formationLabel={formationLabel ?? trFight(lang, "Plain Row", "Hàng Ngang", "平排阵")}
            observedArts={observedArts ?? []} telegraphs={telegraphs} lang={lang}
          />
        </FighterDossierPortal>
      )}
    </div>
  );

  if (portraitNode === null) return unitScrim;
  return (
    <div className="ttd-fight-vitals-unit-wrap">
      {!right && portraitNode}
      {unitScrim}
      {right && portraitNode}
    </div>
  );
}

export interface FightVitalsRowProps {
  readonly sideAName: string;
  readonly sideARealm: number;
  readonly sideAElement: string;
  readonly sideAStance: string;
  readonly trayA: FighterTraySummary;
  readonly qiReserveShareA?: number;
  readonly isPlayerA?: boolean;
  readonly sideAPortraitUrl?: string | null;
  readonly sideAIsLiving?: boolean;
  readonly sideADefeated?: boolean;
  readonly sideBName: string;
  readonly sideBRealm: number;
  readonly sideBElement: string;
  readonly sideBStance: string;
  readonly trayB: FighterTraySummary;
  readonly qiReserveShareB?: number;
  readonly sideBPortraitUrl?: string | null;
  readonly sideBIsLiving?: boolean;
  readonly sideBDefeated?: boolean;
  readonly playback?: FightPlaybackView | null;
  readonly tMs?: number;
  readonly colorblind?: boolean;
  readonly formationLabelA?: string;
  readonly formationLabelB?: string;
  readonly observedArtsA?: readonly string[];
  readonly observedArtsB?: readonly string[];
  readonly telegraphsA?: SideTelegraphState;
  readonly telegraphsB?: SideTelegraphState;
}

/** 3-column Side A / VS / Side B vitals strip matching v1 `26_combat.png`. */
export function FightVitalsRow(props: FightVitalsRowProps) {
  const lang = useWindowLocale();
  const hpRatioA = props.trayA.hpCur / Math.max(1, props.trayA.hpMax);
  const hpRatioB = props.trayB.hpCur / Math.max(1, props.trayB.hpMax);
  const teleA = useMemo(
    () =>
      props.telegraphsA ??
      (props.playback !== undefined
        ? computeSideTelegraphs(props.playback, "A", props.tMs ?? 0, hpRatioA)
        : undefined),
    [hpRatioA, props.playback, props.tMs, props.telegraphsA],
  );
  const teleB = useMemo(
    () =>
      props.telegraphsB ??
      (props.playback !== undefined
        ? computeSideTelegraphs(props.playback, "B", props.tMs ?? 0, hpRatioB)
        : undefined),
    [hpRatioB, props.playback, props.tMs, props.telegraphsB],
  );
  return (
    <div className="ttd-fight-vitals-bar">
      <FighterHeader
        side="A"
        name={props.sideAName}
        realmIndex={props.sideARealm}
        element={props.sideAElement}
        stance={props.sideAStance}
        tray={props.trayA}
        qiReserveShare={props.qiReserveShareA ?? 0}
        isPlayer={props.isPlayerA === true}
        {...(props.sideAPortraitUrl !== undefined ? { portraitUrl: props.sideAPortraitUrl } : {})}
        {...(props.sideAIsLiving !== undefined ? { isLiving: props.sideAIsLiving } : {})}
        {...(props.sideADefeated !== undefined ? { defeated: props.sideADefeated } : {})}
        look={(props.playback?.side_a ?? null) as ExtendedFighterLookDto | null}
        {...(props.formationLabelA !== undefined ? { formationLabel: props.formationLabelA } : {})}
        {...(props.observedArtsA !== undefined ? { observedArts: props.observedArtsA } : {})}
        telegraphs={teleA}
        colorblind={props.colorblind}
        lang={lang}
      />
      <div className="ttd-fight-vs-plaque">VS</div>
      <FighterHeader
        side="B"
        name={props.sideBName}
        realmIndex={props.sideBRealm}
        element={props.sideBElement}
        stance={props.sideBStance}
        tray={props.trayB}
        qiReserveShare={props.qiReserveShareB ?? 0}
        {...(props.sideBPortraitUrl !== undefined ? { portraitUrl: props.sideBPortraitUrl } : {})}
        {...(props.sideBIsLiving !== undefined ? { isLiving: props.sideBIsLiving } : {})}
        {...(props.sideBDefeated !== undefined ? { defeated: props.sideBDefeated } : {})}
        look={(props.playback?.side_b ?? null) as ExtendedFighterLookDto | null}
        {...(props.formationLabelB !== undefined ? { formationLabel: props.formationLabelB } : {})}
        {...(props.observedArtsB !== undefined ? { observedArts: props.observedArtsB } : {})}
        telegraphs={teleB}
        colorblind={props.colorblind}
        lang={lang}
      />
    </div>
  );
}
