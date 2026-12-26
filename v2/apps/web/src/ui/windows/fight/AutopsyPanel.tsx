/**
 * Centered post-fight / live Autopsy Verdict Card mirroring v1 `04_combat.png`.
 *
 * Displayed centered over the painted Combat Arena when playback reaches `Ended`
 * or when opened manually via `Skip to result` / `Autopsy`, featuring Song-Ming
 * vermilion/jade wax seals, `Verdict & Turning Points` | `Damage, Incoming & Qi` tabs,
 * numbered verdict bullets, `Qi Exhaustion` / `Ward Qi Spent` stat plates, and
 * `Open Fight Log (L)` + crimson `Back to the map (Esc)` actions.
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import {
  SEAL_JADE_URL,
  SEAL_VERMILION_URL,
  buildVerdictSummary,
  elementIconUrl,
} from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

export interface AutopsyPanelProps {
  readonly playback: FightPlaybackView | null;
  readonly isPlayerA?: boolean;
  readonly locked?: boolean;
  readonly busy?: boolean;
  readonly onClose: () => void;
  readonly onOpenFightLog: () => void;
  readonly onBackToMap: () => void;
  readonly onNewDuel?: () => void;
}

const CARD_STYLE: CSSProperties = {
  position: "absolute",
  top: "50%",
  left: "50%",
  transform: "translate(-50%, -50%)",
  width: 472,
  maxWidth: "calc(100% - 260px)",
  minWidth: 320,
  maxHeight: "calc(100% - 14px)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "2px solid var(--ttd-brass-bright)",
  borderRadius: 6,
  boxShadow:
    "inset 0 0 0 1px var(--ttd-brass-line), 0 14px 36px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
  zIndex: 28,
  pointerEvents: "auto",
};

const HEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 10,
  padding: "8px 34px 8px 14px",
  borderBottom: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-header)",
  position: "relative",
};

const TAB_ROW_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "center",
  gap: 6,
  padding: "7px 10px 4px 10px",
};

const STAT_PLATE_STYLE: CSSProperties = {
  flex: 1,
  borderRadius: 4,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-recess)",
  padding: "5px 8px",
  display: "flex",
  flexDirection: "column",
  gap: 2,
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

/** Centered Song-Ming Verdict Card & full Combat Autopsy inspector. */
export function AutopsyPanel({
  playback,
  isPlayerA = true,
  locked = false,
  busy = false,
  onClose,
  onOpenFightLog,
  onBackToMap,
  onNewDuel,
}: AutopsyPanelProps) {
  const lang = useWindowLocale();
  const l10n = getWindowL10n();
  const [activeTab, setActiveTab] = useState<"verdict" | "details">("verdict");
  const verdict = useMemo(() => buildVerdictSummary(playback, isPlayerA, lang), [isPlayerA, lang, playback]);
  const sealUrl = verdict.won && !verdict.draw ? SEAL_JADE_URL : SEAL_VERMILION_URL;

  return (
    <aside style={CARD_STYLE} data-testid="fight-autopsy-panel" aria-label={trFight(lang, "Fight Verdict and Autopsy", "Kết Quả & Phân Tích Trận Đấu", "战果与复盘")}>
      <div style={HEAD_STYLE}>
        <img src={sealUrl} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong
          style={{
            fontFamily: "var(--ttd-font-heading)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-large)",
            letterSpacing: "0.01em",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
          }}
        >
          {verdict.headline}
        </strong>
        <img src={sealUrl} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
        <button
          type="button"
          className="ttd-chrome-btn"
          style={{ position: "absolute", right: 6, top: "50%", transform: "translateY(-50%)", width: 22, height: 22 }}
          onClick={onClose}
          aria-label={trFight(lang, "Close verdict", "Đóng bảng kết quả", "关闭战果")}
        >
          ×
        </button>
      </div>

      <div style={TAB_ROW_STYLE}>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${activeTab === "verdict" ? "ttd-btn-active" : ""}`}
          onClick={() => setActiveTab("verdict")}
          data-testid="btn-autopsy-tab-verdict"
        >
          {trFight(lang, "Verdict & Turning Points", "Kết Quả & Bước Ngoặt", "胜负与转折点")}
        </button>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${activeTab === "details" ? "ttd-btn-active" : ""}`}
          onClick={() => setActiveTab("details")}
          data-testid="btn-autopsy-tab-details"
        >
          {trFight(lang, "Damage, Incoming & Qi", "Sát Thương & Linh Lực", "伤害、承伤与灵力")}
        </button>
      </div>

      <div style={{ flex: 1, overflowY: "auto", padding: "6px 14px", display: "flex", flexDirection: "column", gap: 8 }}>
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
                <img
                  src={elementIconUrl(verdict.bulletOneElem)}
                  alt=""
                  width={13}
                  height={13}
                  style={{ objectFit: "contain", flexShrink: 0 }}
                />
                <span>{verdict.bulletOne}</span>
              </li>
              <li>2. {verdict.bulletTwo}</li>
              <li>3. {verdict.bulletThree}</li>
            </ol>

            <div style={{ display: "flex", gap: 8 }}>
              <div style={{ ...STAT_PLATE_STYLE, borderColor: "var(--ttd-player-wood)" }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {trFight(lang, "Qi Exhaustion", "Hao Kiệt Linh Lực", "灵力耗竭")}
                </span>
                <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-player-wood)" }}>
                  {verdict.qiExhaustLabel}
                </strong>
              </div>
              <div style={STAT_PLATE_STYLE}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {trFight(lang, "Ward Qi Spent", "Linh Lực Hộ Thuẫn", "护盾耗灵")}
                </span>
                <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-amber-wood)" }}>
                  {verdict.wardQiSpent.toLocaleString()}
                </strong>
              </div>
            </div>

            {playback.autopsy.slice(0, 1).map((bd, i) => (
              <div
                key={`preview-${bd.label_key}-${i}`}
                style={{
                  borderRadius: 4,
                  border: "1px solid var(--ttd-brass-dim)",
                  backgroundColor: "var(--ttd-recess)",
                  padding: "0 8px 6px 8px",
                }}
              >
                <BreakdownTable breakdown={bd} l10n={l10n} />
              </div>
            ))}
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
              <span>{trFight(lang, "Seed:", "Hạt giống:", "种子：")} {playback.seed}</span>
            </div>

            {playback.autopsy.map((bd, i) => (
              <BreakdownTable key={`${bd.label_key}-${i}`} breakdown={bd} l10n={l10n} />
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
                      <span>[{mc.side}] {mc.art_id}</span>
                      <span style={{ color: "var(--ttd-cinnabar-light)" }}>
                        {mc.first_reason} ×{mc.count}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section>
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
          </>
        )}
      </div>

      <div
        style={{
          display: "flex",
          justifyContent: "center",
          gap: 8,
          padding: "8px 12px 10px 12px",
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
          {trFight(lang, "Back to the map (Esc)", "Về Bản Đồ (Esc)", "返回大地图 (Esc)")}
        </button>
      </div>
    </aside>
  );
}
