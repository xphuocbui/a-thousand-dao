/**
 * v1 Wave-by-Wave Outcome / Result Screen (`src/ui/windows/tribulation_screen.gd:2821-3159`).
 *
 * Renders outcome banner, step-by-step wave reveal (`NextWave`, `ShowResult`, `RevealAllWaves`),
 * per-wave `WaveCard` (boss portrait w/ phase 1/2, HP/Qi end gauges, carry-over Phù Bảo/talisman
 * stock, threat pool mult), and per-wave `WatchFight` replay button. Waves are the server's own
 * `result_waves` (`T-024`); an attempt that never reached the storm shows its outcome alone.
 */

import { useEffect, useRef, useState } from "react";
import {
  PILL_BADGE_STYLE,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  TRIBULATION_BADGE_ICON,
  TRIBULATION_SEAL_VERMILION,
  resolveTribulationBossPortrait,
} from "./tribulation_helpers.js";
import type { TribulationWaveResultDto } from "@ttd/bridge-types";
import type { TribulationResultPayload } from "./tribulation_logic.js";
import { tribulationOutcomeText, waveEndingLabel, waveKindLabel } from "./tribulation_result_labels.js";

const SEAL_JADE = "/assets/ui/ornaments/seal_jade.png";

export interface TribulationResultViewProps {
  readonly result: TribulationResultPayload;
  readonly targetRealmIndex: number;
  /** Combat-art names by id, for the uses each art has left. */
  readonly stockNames?: ReadonlyMap<string, string>;
  readonly lang: UiLang;
  /** Shows every wave and the outcome at once, for a result the player has already stepped through. */
  readonly initialRevealAll?: boolean;
  readonly onContinue: () => void;
  /** Opens Succession once this life is over: death, or ascension out of the mortal world. */
  readonly onProceedToSuccession: () => void;
}

export interface TribulationRevealState {
  readonly revealedCount: number;
  readonly finalShown: boolean;
}

/** Where the step-by-step reveal starts for a result with `waveCount` waves. */
export function computeInitialRevealState(waveCount: number, revealAll = false): TribulationRevealState {
  const n = Math.max(0, Math.trunc(waveCount));
  if (revealAll) return { revealedCount: n, finalShown: true };
  return { revealedCount: Math.min(1, n), finalShown: n <= 1 };
}

function WaveCard({
  wave,
  waveCount,
  stockNames,
  lang,
}: {
  readonly wave: TribulationWaveResultDto;
  readonly waveCount: number;
  readonly stockNames: ReadonlyMap<string, string> | undefined;
  readonly lang: UiLang;
}) {
  const isClimax = wave.is_climax === true;
  const phase2 = (wave.phase ?? 1) >= 2 || isClimax;
  const portraitUrl = resolveTribulationBossPortrait(wave.boss_id, wave.boss_name, phase2);
  const hpPct = wave.hp_max > 0 ? Math.max(0, Math.min(100, Math.round((wave.hp_end / wave.hp_max) * 100))) : 0;
  const qiPct = wave.qi_max > 0 ? Math.max(0, Math.min(100, Math.round((wave.qi_end / wave.qi_max) * 100))) : 0;
  const replayId = wave.replay_fight_id ?? null;

  const watchTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: `ui:tribulation:watch-wave:${wave.wave}`,
    inlineFallback: buildInlineTooltip(
      `ui:tribulation:watch-wave:${wave.wave}`,
      uiText(lang, `Watch Fight — Wave ${wave.wave}`, `Xem Lại — Đợt ${wave.wave}`, `回放第 ${wave.wave} 波雷劫`),
      replayId !== null
        ? uiText(
            lang,
            `${wave.boss_name} · ${wave.seconds.toFixed(1)} s. Opens this wave's recorded combat in Fight Arena.`,
            `${wave.boss_name} · ${wave.seconds.toFixed(1)} giây. Mở lại trận chiến của đợt này.`,
            `${wave.boss_name} · ${wave.seconds.toFixed(1)} 秒。打开本波雷劫战报回放。`,
          )
        : uiText(lang, "No recorded fight replay available for this wave.", "Chưa có bản ghi phát lại cho đợt này.", "此波暂无战报回放。"),
    ),
  });

  const carryParts: string[] = [];
  if (typeof wave.run_pb_charges === "number") {
    const cap = typeof wave.max_pb_charges === "number" ? `/${wave.max_pb_charges}` : "";
    carryParts.push(`${uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")} ${wave.run_pb_charges}${cap}`);
  }
  if (wave.run_remaining) {
    for (const [slotK, count] of Object.entries(wave.run_remaining)) {
      // Talisman stock is keyed `tal:<template>:t<tier>`.
      const template = slotK.replace(/^tal:(.+):t\d+$/, "$1");
      carryParts.push(`${stockNames?.get(template) ?? humanizeSlug(template)} ×${count}`);
    }
  }

  return (
    <article
      data-testid={`tribulation-wave-card-${wave.wave}`}
      style={{
        padding: "10px 12px",
        borderRadius: 3,
        border: `${isClimax ? 2 : 1.5}px solid ${
          isClimax ? "var(--ttd-brass-bright)" : wave.cleared ? "var(--ttd-jade)" : "var(--ttd-cinnabar)"
        }`,
        backgroundColor: isClimax ? "var(--ttd-lacquer-header)" : "var(--ttd-parchment-base)",
        color: isClimax ? "var(--ttd-gold-text)" : "var(--ttd-ink-dark)",
        display: "flex",
        gap: 12,
        alignItems: "flex-start",
      }}
    >
      <div
        style={{
          width: 60,
          height: 60,
          borderRadius: 3,
          overflow: "hidden",
          flexShrink: 0,
          border: `2px solid ${isClimax ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <img
          src={portraitUrl}
          alt={wave.boss_name}
          width={60}
          height={60}
          decoding="sync"
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
        />
      </div>

      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 5 }}>
        {isClimax && (
          <div
            data-testid={`tribulation-heavenly-gate-banner-${wave.wave}`}
            style={{
              padding: "2px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
              letterSpacing: "0.04em",
            }}
          >
            {uiText(
              lang,
              "HEAVENLY GATE CLIMAX — REALM BARRIER (THIÊN MÔN)",
              "CAO TRÀO THIÊN MÔN — CỬU THIÊN GIỚI BÍCH",
              "天门绝劫 — 九天界壁",
            )}
          </div>
        )}

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)" }}>
            {uiText(lang, `Wave ${wave.wave}/${waveCount}`, `Đợt ${wave.wave}/${waveCount}`, `第 ${wave.wave}/${waveCount} 波`)}
            {" · "}
            {wave.boss_name}
            {phase2 ? ` (${uiText(lang, "Phase II", "Hình Thái II", "二阶")})` : ""}
          </strong>
          <span
            style={{
              ...PILL_BADGE_STYLE,
              borderColor: wave.cleared ? "var(--ttd-jade)" : "var(--ttd-cinnabar)",
              color: wave.cleared ? "var(--ttd-jade)" : "var(--ttd-cinnabar)",
              fontWeight: 700,
            }}
          >
            {waveEndingLabel(wave, lang)}
          </span>
        </div>

        <div
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: isClimax ? "var(--ttd-gold-text)" : "var(--ttd-ink-muted)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {uiText(lang, "Time", "Thời gian", "耗时")}: {formatNum(wave.seconds, 1, lang)} s · {uiText(lang, "HP", "Khí huyết", "气血")}: {formatNum(wave.hp_end, 0, lang)}/{formatNum(wave.hp_max, 0, lang)} ({hpPct}%) · {uiText(lang, "Qi", "Linh lực", "灵力")}: {formatNum(wave.qi_end, 0, lang)}/{formatNum(wave.qi_max, 0, lang)} ({qiPct}%)
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8 }}>
          <div className="ttd-kit-bar-trough" style={{ height: 8 }} aria-label={`${uiText(lang, "HP", "Khí huyết", "气血")} ${hpPct}%`}>
            <div
              style={{
                height: "100%",
                width: `${hpPct}%`,
                backgroundColor:
                  hpPct >= 50 ? "var(--ttd-cult-bar-fill)" : hpPct >= 25 ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)",
                borderRadius: 2,
              }}
            />
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 8 }} aria-label={`${uiText(lang, "Qi", "Linh lực", "灵力")} ${qiPct}%`}>
            <div
              style={{
                height: "100%",
                width: `${qiPct}%`,
                backgroundColor: "var(--ttd-player-wood)",
                borderRadius: 2,
              }}
            />
          </div>
        </div>

        {carryParts.length > 0 && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: isClimax ? "var(--ttd-gold-tab)" : "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Carry-over stock after wave:", "Dự trữ còn lại sau đợt:", "波后余量：")} {carryParts.join(" · ")}
          </div>
        )}

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: isClimax ? "var(--ttd-gold-text)" : "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Strikes at", "Công kích", "攻击")}: {waveKindLabel(wave.main_kind, lang)}
            {typeof wave.m_eff === "number" ? ` · ×${formatNum(wave.m_eff, 2, lang)}` : ""}
            {wave.m_capped ? ` [${uiText(lang, "Capped", "Chạm trần", "达上限")}]` : ""}
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={replayId === null}
            data-testid={`btn-tribulation-watch-wave-${wave.wave}`}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 9px" }}
            onClick={() => {
              if (replayId !== null) navigateToWindow("fight", replayId, "playback");
            }}
            {...watchTip}
          >
            {uiText(lang, "Watch Fight", "Xem Trận Đấu", "回放战斗")}
          </button>
        </div>
      </div>
    </article>
  );
}

/** Step-by-step Wave Outcome & Result Hall matching v1 `tribulation_screen.gd:_build_result`. */
export function TribulationResultView({
  result,
  targetRealmIndex,
  stockNames,
  lang,
  initialRevealAll = false,
  onContinue,
  onProceedToSuccession,
}: TribulationResultViewProps) {
  const [reveal, setReveal] = useState<TribulationRevealState>(() => computeInitialRevealState(result.waves.length, initialRevealAll));
  const [revealedFor, setRevealedFor] = useState(result);
  // Another attempt can replace the result in place; its waves must start hidden behind their own steps.
  if (revealedFor !== result) {
    setRevealedFor(result);
    setReveal(computeInitialRevealState(result.waves.length, initialRevealAll));
  }
  const { revealedCount, finalShown } = reveal;
  const shownCount = Math.min(result.waves.length, Math.max(0, revealedCount));

  // The attempt is confirmed from the footer or the odds card, both below where this view appears.
  const rootRef = useRef<HTMLElement | null>(null);
  useEffect(() => {
    rootRef.current?.scrollIntoView({ block: "start" });
  }, [result]);

  const revealNext = (): void => {
    if (shownCount < result.waves.length) {
      setReveal({ revealedCount: shownCount + 1, finalShown: false });
    } else {
      setReveal({ revealedCount: shownCount, finalShown: true });
    }
  };

  const revealAll = (): void => {
    setReveal(computeInitialRevealState(result.waves.length, true));
  };

  const outcome = tribulationOutcomeText(result, targetRealmIndex, lang);
  const title = finalShown
    ? outcome.title
    : uiText(
        lang,
        `Heavenly Tribulation: wave ${shownCount} of ${result.wave_count}`,
        `Thiên Kiếp: đợt ${shownCount} / ${result.wave_count}`,
        `天劫：第 ${shownCount} / ${result.wave_count} 波`,
      );

  return (
    <section
      ref={rootRef}
      className="ttd-v1-inset"
      data-testid="tribulation-result-view"
      style={{ padding: "10px 12px", display: "flex", flexDirection: "column", gap: 10 }}
    >
      {/* Outcome Hero Banner */}
      <header
        data-testid="tribulation-result-hero"
        data-outcome={!finalShown ? "unfolding" : result.survived ? "survived" : result.fatal ? "fatal" : "failed"}
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 12,
          padding: "10px 14px",
          borderRadius: 3,
          border: `2px solid ${finalShown && result.survived ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)"}`,
          backgroundColor:
            finalShown && result.survived
              ? "var(--ttd-codex-known-bg)"
              : finalShown
                ? "var(--ttd-crimson-lacquer)"
                : "var(--ttd-lacquer-header)",
          color: "var(--ttd-gold-tab)",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 10, minWidth: 0 }}>
          <img
            src={finalShown ? (result.survived ? SEAL_JADE : TRIBULATION_SEAL_VERMILION) : TRIBULATION_BADGE_ICON}
            alt=""
            aria-hidden="true"
            width={34}
            height={34}
            decoding="sync"
          />
          <div style={{ minWidth: 0 }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
              {title}
            </strong>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
              {finalShown
                ? outcome.line
                : uiText(lang, "Reveal each wave, or show them all at once.", "Xem từng đợt, hoặc hiện tất cả cùng lúc.", "可逐波查看，或一次展开全部。")}
            </div>
          </div>
        </div>
      </header>

      {/* Revealed Waves */}
      {result.waves.length > 0 && <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="tribulation-wave-list">
        {result.waves.slice(0, shownCount).map((wave) => (
          <WaveCard
            key={`wave-${wave.wave}`}
            wave={wave}
            waveCount={result.wave_count}
            stockNames={stockNames}
            lang={lang}
          />
        ))}
      </div>}

      {/* Step-by-Step Progression Controls */}
      {!finalShown ? (
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }} data-testid="tribulation-wave-progression">
          {shownCount < result.waves.length ? (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              data-testid="btn-tribulation-next-wave"
              onClick={revealNext}
            >
              {uiText(
                lang,
                `Next Wave (${shownCount + 1}/${result.wave_count})`,
                `Đợt Kế Tiếp (${shownCount + 1}/${result.wave_count})`,
                `下一波（${shownCount + 1}/${result.wave_count}）`,
              )}
            </button>
          ) : (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              data-testid="btn-tribulation-show-result"
              onClick={revealNext}
            >
              {uiText(lang, "View Final Result", "Xem Kết Quả Cuối", "查看最终结果")}
            </button>
          )}
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-tribulation-reveal-all"
            onClick={revealAll}
          >
            {uiText(lang, "Show All Waves", "Hiện Tất Cả", "展开全部波次")}
          </button>
        </div>
      ) : (
        <>
          <hr style={FILIGREE_RULE_STYLE} />
          <div
            data-testid="tribulation-final-outcome"
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 10,
              flexWrap: "wrap",
              fontSize: "var(--ttd-text-compact)",
              color: "var(--ttd-ink-dark)",
            }}
          >
            <strong>{outcome.closing}</strong>
            {result.fatal || (result.survived && result.is_ascension) ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                data-testid="btn-tribulation-proceed-succession"
                onClick={onProceedToSuccession}
              >
                {uiText(lang, "Proceed to Succession", "Tiến tới Truyền Thừa", "前往传承")}
              </button>
            ) : (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                data-testid="btn-tribulation-result-continue"
                onClick={onContinue}
              >
                {uiText(lang, "Continue", "Tiếp Tục", "继续")}
              </button>
            )}
          </div>
        </>
      )}
    </section>
  );
}
