/**
 * v1 Wave-by-Wave Outcome / Result Screen (`src/ui/windows/tribulation_screen.gd:2821-3159`).
 *
 * Renders outcome banner, step-by-step wave reveal (`NextWave`, `ShowResult`, `RevealAllWaves`),
 * per-wave `WaveCard` (boss portrait w/ phase 1/2, HP/Qi end gauges, carry-over Phù Bảo/talisman
 * stock, threat pool mult), and per-wave `WatchFight` replay button.
 */

import { useState } from "react";
import {
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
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
import type { TribulationResultPayload, TribulationWaveResultDto } from "./tribulation_logic.js";

const SEAL_JADE = "/assets/ui/ornaments/seal_jade.png";

export interface TribulationResultViewProps {
  readonly result: TribulationResultPayload;
  readonly targetRealmIndex: number;
  readonly fallbackReplayFightId: string | null;
  readonly lang: UiLang;
  readonly onContinue: () => void;
}

function WaveCard({
  wave,
  waveCount,
  fallbackReplayFightId,
  lang,
}: {
  readonly wave: TribulationWaveResultDto;
  readonly waveCount: number;
  readonly fallbackReplayFightId: string | null;
  readonly lang: UiLang;
}) {
  const isClimax = wave.is_climax === true;
  const phase2 = (wave.phase ?? 1) >= 2 || isClimax;
  const portraitUrl = resolveTribulationBossPortrait(wave.boss_id, wave.boss_name, phase2);
  const hpPct = wave.hp_max > 0 ? Math.max(0, Math.min(100, Math.round((wave.hp_end / wave.hp_max) * 100))) : 0;
  const qiPct = wave.qi_max > 0 ? Math.max(0, Math.min(100, Math.round((wave.qi_end / wave.qi_max) * 100))) : 0;
  const replayId = wave.replay_fight_id ?? fallbackReplayFightId;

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
    carryParts.push(`Phù Bảo ${wave.run_pb_charges}/${Math.max(1, wave.max_pb_charges ?? 3)}`);
  }
  if (wave.run_remaining) {
    for (const [slotK, count] of Object.entries(wave.run_remaining)) {
      carryParts.push(`${slotK} ×${count}`);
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
            {wave.cleared ? uiText(lang, "✓ Cleared", "✓ Vượt Qua", "✓ 渡过") : uiText(lang, "✗ Failed", "✗ Thất Bại", "✗ 败北")}
          </span>
        </div>

        <div
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: isClimax ? "var(--ttd-gold-text)" : "var(--ttd-ink-muted)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {uiText(lang, "Time", "Thời gian", "耗时")}: {wave.seconds.toFixed(1)} s · HP: {formatNum(wave.hp_end, 0)}/{formatNum(wave.hp_max, 0)} ({hpPct}%) · Qi: {formatNum(wave.qi_end, 0)}/{formatNum(wave.qi_max, 0)} ({qiPct}%)
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8 }}>
          <div className="ttd-kit-bar-trough" style={{ height: 8 }} aria-label={`HP ${hpPct}%`}>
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
          <div className="ttd-kit-bar-trough" style={{ height: 8 }} aria-label={`Qi ${qiPct}%`}>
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
            {uiText(lang, "Threat pool", "Nguồn kiếp", "劫源")}: {wave.main_kind ?? "thunder"} · ×{(wave.m_eff ?? 1).toFixed(2)}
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
  fallbackReplayFightId,
  lang,
  onContinue,
}: TribulationResultViewProps) {
  const [revealedCount, setRevealedCount] = useState<number>(() => (result.waves.length > 0 ? 1 : 0));
  const [finalShown, setFinalShown] = useState<boolean>(() => result.waves.length <= 1);
  const shownCount = Math.min(result.waves.length, Math.max(0, revealedCount));

  const revealNext = (): void => {
    if (shownCount < result.waves.length) {
      setRevealedCount((n) => Math.min(result.waves.length, n + 1));
    } else {
      setFinalShown(true);
    }
  };

  const revealAll = (): void => {
    setRevealedCount(result.waves.length);
    setFinalShown(true);
  };

  const outcomeTitle = finalShown
    ? result.survived
      ? uiText(
          lang,
          `Heavenly Tribulation Survived (${result.waves_cleared}/${result.wave_count} waves cleared)`,
          `Vượt Qua Thiên Kiếp (${result.waves_cleared}/${result.wave_count} đợt)`,
          `渡劫成功（通过 ${result.waves_cleared}/${result.wave_count} 波）`,
        )
      : uiText(
          lang,
          `Heavenly Tribulation Failed (${result.waves_cleared}/${result.wave_count} waves cleared)`,
          `Độ Kiếp Thất Bại (${result.waves_cleared}/${result.wave_count} đợt)`,
          `渡劫失败（通过 ${result.waves_cleared}/${result.wave_count} 波）`,
        )
    : uiText(
        lang,
        `Heavenly Tribulation — Wave ${shownCount} of ${result.wave_count}`,
        `Thiên Kiếp — Đợt ${shownCount} / ${result.wave_count}`,
        `天劫进行 — 第 ${shownCount} / ${result.wave_count} 波`,
      );

  return (
    <section
      className="ttd-v1-inset"
      data-testid="tribulation-result-view"
      style={{ padding: "10px 12px", display: "flex", flexDirection: "column", gap: 10 }}
    >
      {/* Outcome Hero Banner */}
      <header
        data-testid="tribulation-result-hero"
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
              {outcomeTitle}
            </strong>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
              {finalShown && result.survived
                ? uiText(
                    lang,
                    `Ascended into ${formatRealm(targetRealmIndex, lang)}.`,
                    `Đã bước vào cảnh giới ${formatRealm(targetRealmIndex, lang)}.`,
                    `已踏入 ${formatRealm(targetRealmIndex, lang)} 境界。`,
                  )
                : result.summary}
            </div>
          </div>
        </div>
      </header>

      {/* Revealed Waves */}
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="tribulation-wave-list">
        {result.waves.slice(0, shownCount).map((wave) => (
          <WaveCard
            key={`wave-${wave.wave}`}
            wave={wave}
            waveCount={result.wave_count}
            fallbackReplayFightId={fallbackReplayFightId}
            lang={lang}
          />
        ))}
      </div>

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
            <div>
              <strong>
                {result.survived
                  ? uiText(lang, "Tribulation Cleared — Claim Reward or Continue", "Độ Kiếp Thành Công — Nhận Thưởng hoặc Tiếp Tục", "渡劫成功 — 领取赐福或继续")
                  : result.fatal
                    ? uiText(lang, "Tribulation Claimed Your Life — Proceed to Succession", "Thiên Kiếp Đoạt Mệnh — Chuyển Sang Truyền Thừa", "天劫陨落 — 前往传承")
                    : uiText(lang, "Breakthrough Repelled — Recover and Prepare Again", "Đột Phá Bất Thành — Điều Tức Chuẩn Bị Lại", "突破受阻 — 调息再战")}
              </strong>
              {result.notes.length > 0 && (
                <ul style={{ margin: "4px 0 0", paddingLeft: 18, color: "var(--ttd-ink-muted)" }}>
                  {result.notes.map((n, idx) => (
                    <li key={`rn-${idx}`}>{n}</li>
                  ))}
                </ul>
              )}
            </div>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              data-testid="btn-tribulation-result-continue"
              onClick={onContinue}
            >
              {uiText(lang, "Continue", "Tiếp Tục", "继续")}
            </button>
          </div>
        </>
      )}
    </section>
  );
}
