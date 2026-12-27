/**
 * Centered post-fight / live Autopsy Verdict Card mirroring v1 `26_combat.png` (`V06` P1-9).
 *
 * Features `540px` (`460px` @720p) frame, 4 brass corner flourishes, `32x32` jade/vermilion
 * wax seals, `divider_brass_filigree.png`, 2x2 Turning-Point Metric Grid (`Qi Exhaustion`,
 * `Ward Qi Spent`, `Fatigue`, `Evades`), clickable `Missed-Cast Jump` rows on Tab 1,
 * full `BreakdownTable` on Tab 2, and `Open Fight Log (L)` + `Back to Map (Esc)` actions.
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { L10nStore, type TranslationParams } from "../../../l10n/index.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { AutopsyMetricGrid, formatMissedCastReason } from "./AutopsyMetricGrid.js";
import {
  CORNER_FLOURISH_URL,
  SEAL_JADE_URL,
  SEAL_VERMILION_URL,
  SYM_FORMATION_ICON,
  artIconUrl,
  buildVerdictSummary,
  prettySlug,
} from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import { isFightDevMode } from "./fight_screen_helpers.js";

export interface AutopsyPanelProps {
  readonly playback: FightPlaybackView | null;
  readonly isPlayerA?: boolean;
  readonly locked?: boolean;
  readonly busy?: boolean;
  readonly showDevDebug?: boolean;
  readonly escExitsToMap?: boolean;
  readonly onClose: () => void;
  readonly onOpenFightLog: () => void;
  readonly onBackToMap: () => void;
  readonly onSeekMs?: (tMs: number) => void;
  readonly onOpenFormationEditor?: () => void;
  readonly onNewDuel?: () => void;
}

class AutopsyBreakdownL10n extends L10nStore {
  private readonly inner: L10nStore | undefined;
  private readonly overrides: Readonly<Record<string, string>>;

  constructor(inner: L10nStore | undefined, overrides: Readonly<Record<string, string>>) {
    super();
    this.inner = inner;
    this.overrides = overrides;
  }

  override activeLocale(): string {
    return this.inner?.activeLocale() ?? "en";
  }

  override t(key: string, vars?: TranslationParams, ctx: string = ""): string {
    const direct = this.overrides[key];
    if (direct !== undefined) return direct;
    return this.inner !== undefined ? this.inner.t(key, vars, ctx) : `[MISSING:${key}]`;
  }
}

const HEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 10,
  padding: "9px 32px 6px 32px",
  backgroundColor: "var(--ttd-lacquer-header)",
  position: "relative",
};

const TAB_ROW_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "center",
  gap: 6,
  padding: "6px 12px 4px 12px",
};

const CHIP_STYLE: CSSProperties = {
  display: "inline-block",
  padding: "1px 6px",
  fontSize: "var(--ttd-text-xs)",
  borderRadius: 2,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood)",
  color: "var(--ttd-parchment)",
};

const CORNER_SIZE_STYLE: CSSProperties = {
  width: 18,
  height: 18,
};

/** Centered Song-Ming Verdict Card & full Combat Autopsy inspector. */
export function AutopsyPanel({
  playback,
  isPlayerA = true,
  locked = false,
  busy = false,
  showDevDebug,
  escExitsToMap = true,
  onClose,
  onOpenFightLog,
  onBackToMap,
  onSeekMs,
  onOpenFormationEditor,
  onNewDuel,
}: AutopsyPanelProps) {
  const lang = useWindowLocale();
  const l10n = getWindowL10n();
  const isDevMode = isFightDevMode(showDevDebug);
  const [activeTab, setActiveTab] = useState<"verdict" | "details">("verdict");
  const verdict = useMemo(() => buildVerdictSummary(playback, isPlayerA, lang), [isPlayerA, lang, playback]);
  const sealUrl = verdict.won && !verdict.draw ? SEAL_JADE_URL : SEAL_VERMILION_URL;
  const sideAName = playback?.side_a.name?.trim() || trFight(lang, "Fighter A", "Bên A", "甲修");
  const sideBName = playback?.side_b.name?.trim() || trFight(lang, "Fighter B", "Bên B", "乙修");
  const autopsyL10n = useMemo(() => {
    const dealtLabel = trFight(lang, "Damage Dealt", "Sát Thương Gây Ra", "造成伤害");
    const takenLabel = trFight(lang, "Damage Taken", "Sát Thương Nhận", "承受伤害");
    const qiLabel = trFight(lang, "Qi Spent", "Linh Lực Tiêu Hao", "灵力消耗");
    return new AutopsyBreakdownL10n(l10n, {
      "fight.side_a.dealt": `${sideAName} — ${dealtLabel}`,
      "fight.side_b.dealt": `${sideBName} — ${dealtLabel}`,
      "fight.side_a.taken": `${sideAName} — ${takenLabel}`,
      "fight.side_b.taken": `${sideBName} — ${takenLabel}`,
      "fight.side_a.qi": `${sideAName} — ${qiLabel}`,
      "fight.side_b.qi": `${sideBName} — ${qiLabel}`,
    });
  }, [l10n, lang, sideAName, sideBName]);

  return (
    <aside
      className="ttd-fight-autopsy-card ttd-kit-card-framed"
      data-testid="fight-autopsy-panel"
      aria-label={trFight(lang, "Fight Verdict and Autopsy", "Kết Quả & Phân Tích Trận Đấu", "战果与复盘")}
    >
      <img src={CORNER_FLOURISH_URL} alt="" className="ttd-kit-corner-tl" style={CORNER_SIZE_STYLE} aria-hidden="true" />
      <img src={CORNER_FLOURISH_URL} alt="" className="ttd-kit-corner-tr" style={CORNER_SIZE_STYLE} aria-hidden="true" />
      <img src={CORNER_FLOURISH_URL} alt="" className="ttd-kit-corner-bl" style={CORNER_SIZE_STYLE} aria-hidden="true" />
      <img src={CORNER_FLOURISH_URL} alt="" className="ttd-kit-corner-br" style={CORNER_SIZE_STYLE} aria-hidden="true" />

      <div style={HEAD_STYLE}>
        <img src={sealUrl} alt="" width={32} height={32} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong
          className="ttd-heading-on-wood"
          style={{
            fontFamily: "var(--ttd-font-heading)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-heading)",
            letterSpacing: "0.01em",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
          }}
        >
          {verdict.headline}
        </strong>
        <img src={sealUrl} alt="" width={32} height={32} style={{ objectFit: "contain", flexShrink: 0 }} />
        <button
          type="button"
          className="ttd-chrome-btn"
          style={{ position: "absolute", right: 8, top: 8, width: 22, height: 22 }}
          onClick={onClose}
          aria-label={trFight(lang, "Close verdict", "Đóng bảng kết quả", "关闭战果")}
          data-testid="btn-autopsy-close"
        >
          ×
        </button>
      </div>

      <div className="ttd-filigree-rule" aria-hidden="true" />

      <div style={TAB_ROW_STYLE}>
        <button
          type="button"
          className={`ttd-v1-tab ${activeTab === "verdict" ? "ttd-v1-tab-active" : ""}`}
          style={{ minHeight: 26, padding: "3px 10px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => setActiveTab("verdict")}
          data-testid="btn-autopsy-tab-verdict"
        >
          {trFight(lang, "Verdict & Turning Points", "Kết Quả & Bước Ngoặt", "胜负与转折点")}
        </button>
        <button
          type="button"
          className={`ttd-v1-tab ${activeTab === "details" ? "ttd-v1-tab-active" : ""}`}
          style={{ minHeight: 26, padding: "3px 10px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => setActiveTab("details")}
          data-testid="btn-autopsy-tab-details"
        >
          {trFight(lang, "Damage, Incoming & Qi", "Sát Thương & Linh Lực", "伤害、承伤与灵力")}
        </button>
      </div>

      <div style={{ flex: 1, overflowY: "auto", padding: "6px 14px 8px", display: "flex", flexDirection: "column", gap: 8 }}>
        {playback === null && (
          <div style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-small)", textAlign: "center", padding: 12 }}>
            {trFight(lang, "Run a practice fight to inspect verdict & breakdowns.", "Chạy trận tỷ thí để xem kết quả và phân tích.", "运行演武以查看胜负与明细。")}
          </div>
        )}

        {playback !== null && activeTab === "verdict" && (
          <>
            <ol
              style={{
                margin: 0,
                padding: 0,
                listStyle: "none",
                display: "flex",
                flexDirection: "column",
                gap: 3,
                textAlign: "center",
                fontSize: "var(--ttd-text-compact)",
                color: "var(--ttd-gold-text)",
              }}
            >
              <li style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 5 }}>
                <span>1.</span>
                <InlineSymbol id={verdict.bulletOneIconId} size={15} testId="autopsy-bullet1-icon" />
                <span>{verdict.bulletOne}</span>
              </li>
              <li style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 5 }}>
                <span>2.</span>
                {verdict.topArtId.length > 0 && (
                  <img
                    src={artIconUrl(verdict.topArtId)}
                    alt=""
                    aria-hidden="true"
                    width={16}
                    height={16}
                    decoding="sync"
                    style={{ width: 16, height: 16, borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
                    data-testid="autopsy-bullet2-icon"
                    onError={(ev) => {
                      ev.currentTarget.src = SYM_FORMATION_ICON;
                    }}
                  />
                )}
                <span>{verdict.bulletTwo}</span>
              </li>
              <li>3. {verdict.bulletThree}</li>
            </ol>

            <AutopsyMetricGrid
              verdict={verdict}
              missedCasts={playback.missed_casts}
              lang={lang}
              onSeekMs={onSeekMs}
              onOpenFormationEditor={onOpenFormationEditor}
            />
          </>
        )}

        {playback !== null && activeTab === "details" && (
          <>
            <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-parchment)" }}>
              <span>
                {trFight(lang, "Turning Point:", "Bước Ngoặt:", "转折点：")}{" "}
                <strong style={{ color: "var(--ttd-amber-wood)" }}>{verdict.turningPoint}</strong>
              </span>
              <span>{trFight(lang, "Rows:", "Dòng:", "条数：")} {playback.log_rows.length}</span>
              {isDevMode && (
                <span data-testid="autopsy-dev-seed">{trFight(lang, "Seed:", "Hạt giống:", "种子：")} {playback.seed}</span>
              )}
            </div>

            {playback.autopsy.map((bd, i) => (
              <BreakdownTable key={`${bd.label_key}-${i}`} breakdown={bd} l10n={autopsyL10n} />
            ))}

            <section>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass)", textTransform: "uppercase", marginBottom: 4 }}>
                {trFight(lang, "Missed Casts", "Pháp Thuật Lỡ Nhịp", "未施展法术")} ({playback.missed_casts.length})
              </div>
              {playback.missed_casts.length === 0 ? (
                <div style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)" }}>
                  {trFight(lang, "None — all scheduled arts fired cleanly.", "Không có — mọi pháp thuật đều thi triển trơn tru.", "无——所有排程法术均顺利施展。")}
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                  {playback.missed_casts.map((mc, idx) => (
                    <div
                      key={`${mc.side}-${mc.art_id}-${idx}`}
                      style={{
                        padding: "3px 6px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-rosewood)",
                        fontSize: "var(--ttd-text-xs)",
                        display: "flex",
                        justifyContent: "space-between",
                        gap: 6,
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0 }}>
                        <img
                          src={artIconUrl(mc.art_id)}
                          alt=""
                          aria-hidden="true"
                          width={16}
                          height={16}
                          decoding="sync"
                          style={{ width: 16, height: 16, borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
                          onError={(ev) => {
                            ev.currentTarget.src = SYM_FORMATION_ICON;
                          }}
                        />
                        <strong style={{ color: mc.side === "A" ? "var(--ttd-player-wood)" : "var(--ttd-cinnabar-light)" }}>
                          {mc.side === "A" ? sideAName : sideBName}
                        </strong>{" "}
                        · {prettySlug(mc.art_id)}
                      </span>
                      <span style={{ color: "var(--ttd-cinnabar-light)" }}>
                        {formatMissedCastReason(mc.first_reason, lang)} ×{mc.count}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </section>

            {isDevMode && (
              <section data-testid="autopsy-dev-cues">
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass)", textTransform: "uppercase", marginBottom: 4 }}>
                  {trFight(lang, "VFX Recipes", "Hiệu Ứng", "特效")} ({playback.vfx_recipe_keys.length}) &amp; SFX ({playback.sfx_cue_keys.length})
                </div>
                <div style={{ display: "flex", flexWrap: "wrap", gap: 3 }}>
                  {playback.vfx_recipe_keys.slice(0, 12).map((k) => (
                    <span key={`vfx-${k}`} style={CHIP_STYLE}>{k}</span>
                  ))}
                  {playback.sfx_cue_keys.slice(0, 8).map((k) => (
                    <span key={`sfx-${k}`} style={{ ...CHIP_STYLE, borderColor: "var(--ttd-brass-dim)" }}>{k}</span>
                  ))}
                </div>
              </section>
            )}
          </>
        )}
      </div>

      <div
        style={{
          display: "flex",
          justifyContent: "center",
          gap: 10,
          padding: "8px 14px 10px 14px",
          borderTop: "1px solid var(--ttd-brass-dim)",
          backgroundColor: "var(--ttd-lacquer-bg)",
        }}
      >
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onOpenFightLog}
          data-testid="btn-verdict-open-log"
        >
          {trFight(lang, "Open Fight Log (L)", "Mở Nhật Ký Đấu (L)", "打开战报 (L)")}
        </button>
        {onNewDuel !== undefined && !locked && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={locked || busy}
            onClick={onNewDuel}
            data-testid="btn-fight-new"
          >
            {trFight(lang, "Rematch", "Đấu Lại", "再战")}
          </button>
        )}
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          onClick={onBackToMap}
          data-testid="btn-verdict-back-map"
        >
          {escExitsToMap
            ? trFight(lang, "Back to Map (Esc)", "Quay về bản đồ (Esc)", "返回地图 (Esc)")
            : trFight(lang, "Back to Map", "Quay về bản đồ", "返回地图")}
        </button>
      </div>
    </aside>
  );
}
