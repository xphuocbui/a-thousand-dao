/**
 * Own-Monument Active Management Card for Cave Abode (`abode/`, audit #25).
 *
 * Replaces static image frame with v1's 3-band Monument banner, stage medallions
 * (`1..5` + refinement seal), pool funding progress bar, pledge stepper, and
 * next-work actions (`Pledge Stones`, `Fund Stage`, `Repair`).
 */

import { useState } from "react";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";

export interface AbodeMonumentCardProps {
  readonly placeId: string | null;
  readonly arrayLevel: number;
  readonly playerBalance: number;
  readonly artUrl: string;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly ownMonumentId?: string | null;
  readonly ownMonumentKind?: string | null;
  readonly ownMonumentStage?: number | undefined;
  readonly ownMonumentPoolLt?: number | undefined;
  readonly ownMonumentTargetLt?: number | undefined;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
  ) => Promise<void>;
}

/** Active Monument management widget with stage medallions, pool funding bar, pledge stepper & actions. */
export function AbodeMonumentCard({
  placeId,
  arrayLevel,
  playerBalance,
  artUrl,
  busyCmd,
  lang,
  ownMonumentId,
  ownMonumentKind,
  ownMonumentStage,
  ownMonumentPoolLt,
  ownMonumentTargetLt,
  onRunAction,
}: AbodeMonumentCardProps) {
  const maxStages = 5;
  const hasLiveStage = typeof ownMonumentStage === "number" && Number.isFinite(ownMonumentStage) && ownMonumentStage > 0;
  const currentStage = hasLiveStage
    ? Math.max(1, Math.min(maxStages, Math.trunc(ownMonumentStage)))
    : Math.max(0, Math.min(maxStages, Math.trunc(arrayLevel)));
  const hasLiveTarget = typeof ownMonumentTargetLt === "number" && Number.isFinite(ownMonumentTargetLt) && ownMonumentTargetLt > 0;
  const stageTargetLt = hasLiveTarget ? Math.round(ownMonumentTargetLt) : 0;
  const hasLivePool = typeof ownMonumentPoolLt === "number" && Number.isFinite(ownMonumentPoolLt) && ownMonumentPoolLt >= 0;
  const estPoolLt = hasLivePool ? Math.round(ownMonumentPoolLt) : 0;
  const poolPct = stageTargetLt > 0 ? Math.max(0, Math.min(100, Math.round((estPoolLt / stageTargetLt) * 100))) : 0;
  const [pledgeLt, setPledgeLt] = useState<number>(100);
  const projectId = (ownMonumentId && ownMonumentId.length > 0 ? ownMonumentId : null) ?? placeId ?? "";
  const monumentTitle = ownMonumentKind && ownMonumentKind.length > 0
    ? ownMonumentKind.replace(/_/g, " ")
    : uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận", "聚灵大阵");
  const affordable = playerBalance >= pledgeLt;
  const canAct = projectId.length > 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="abode-monument-active-card">
      {/* 3-Band Carved Monument Banner: Title Above -> Pure Art -> Stage Medallions Below */}
      <div
        style={{
          border: "2px solid var(--ttd-brass-bright)",
          borderRadius: 2,
          overflow: "hidden",
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            padding: "5px 10px",
            backgroundColor: "var(--ttd-lacquer-header)",
            borderBottom: "1px solid var(--ttd-brass-dim)",
            color: "var(--ttd-gold-tab)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <strong>{monumentTitle}</strong>
          <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-delta-pos-wood)", backgroundColor: "var(--ttd-lacquer-bg)" }}>
            {uiText(lang, "Own-Ground", "Tư Phủ", "自有奇观")}
          </span>
        </div>

        <div className="ttd-abode-monument-frame" style={{ maxWidth: "100%", border: "none", borderRadius: 0 }} data-testid="abode-monument-art">
          <img
            src={artUrl}
            alt={uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận", "聚灵大阵")}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 42%", display: "block" }}
          />
        </div>

        <div
          data-testid="abode-monument-stage-medallions"
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            padding: "6px 10px",
            backgroundColor: "var(--ttd-lacquer-header)",
            borderTop: "1px solid var(--ttd-brass-dim)",
            flexWrap: "wrap",
          }}
        >
          <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            {Array.from({ length: maxStages }, (_, idx) => {
              const stageNum = idx + 1;
              const done = stageNum <= currentStage;
              return (
                <span
                  key={stageNum}
                  data-testid={`abode-monument-medallion-${stageNum}`}
                  style={{
                    width: 24,
                    height: 24,
                    borderRadius: "50%",
                    border: `2px solid ${done ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`,
                    backgroundColor: done ? "var(--ttd-jade)" : "var(--ttd-lacquer-bg)",
                    color: "var(--ttd-gold-tab)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                  }}
                >
                  {stageNum}
                </span>
              );
            })}
          </div>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
            {uiText(lang, `Stage ${currentStage}/${maxStages}`, `Tầng ${currentStage}/${maxStages}`, `第 ${currentStage}/${maxStages} 阶`)}
          </span>
        </div>
      </div>

      {/* Pool Funding Progress Bar */}
      <div
        data-testid="abode-monument-pool-bar"
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 4,
          padding: "8px 10px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-base)",
          fontSize: "var(--ttd-text-xs)",
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Stage Funding Pool", "Quỹ Khởi Công Tầng Kế", "下阶筹资进度")}</span>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {stageTargetLt > 0 ? (
              <>
                <SpiritStoneAmount amount={`${estPoolLt} / ${stageTargetLt}`} mode="icon_unit" size={13} /> ({poolPct}%)
              </>
            ) : (
              uiText(lang, "Pool target pending server quote", "Chờ báo giá từ máy chủ", "待服务器报价")
            )}
          </strong>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 10, minHeight: 10 }}>
          <div style={{ height: "100%", width: `${poolPct}%`, backgroundColor: "var(--ttd-brass-bright)", borderRadius: 2 }} />
        </div>
      </div>

      {/* Pledge Stepper & Next-Work Actions */}
      <div style={{ ...FILTER_ROW_STYLE, justifyContent: "space-between" }} data-testid="abode-monument-controls">
        <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pledge:", "Góp quỹ:", "筹资：")}</span>
          <button type="button" className="ttd-wood-btn" disabled={pledgeLt <= 50} onClick={() => setPledgeLt((p) => Math.max(50, p - 50))}>-50</button>
          <input
            type="number"
            min={50}
            step={50}
            className="ttd-input"
            style={{ flex: "none", width: 76, textAlign: "center" }}
            value={pledgeLt}
            data-testid="abode-monument-pledge-input"
            aria-label={uiText(lang, "Monument pledge amount", "Số linh thạch góp quỹ", "奇观筹资金额")}
            onChange={(ev) => setPledgeLt(Math.max(10, Math.round(Number(ev.target.value) || 50)))}
          />
          <button type="button" className="ttd-wood-btn" onClick={() => setPledgeLt((p) => p + 50)}>+50</button>
        </div>

        <div style={FILTER_ROW_STYLE}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyCmd || !affordable || !canAct}
            data-testid="btn-abode-monument-pledge"
            onClick={() =>
              void onRunAction(
                () => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: "pledge", amount_lt: pledgeLt }),
                "abode_heal",
              )
            }
          >
            {uiText(lang, `Pledge ${pledgeLt} LT`, `Góp ${pledgeLt} LT`, `筹资 ${pledgeLt} 灵石`)}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd || currentStage >= maxStages || !canAct || stageTargetLt <= 0}
            data-testid="btn-abode-monument-fund"
            onClick={() =>
              void onRunAction(
                () => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: "fund", amount_lt: stageTargetLt }),
                "abode_heal",
              )
            }
          >
            {uiText(lang, "Fund Next Stage", "Khởi Công Tầng Kế", "推进下阶")}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd || !canAct}
            data-testid="btn-abode-monument-repair"
            onClick={() =>
              void onRunAction(
                () => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: "repair", amount_lt: pledgeLt }),
                "abode_heal",
              )
            }
          >
            {uiText(lang, "Repair", "Tu Sửa", "修缮")}
          </button>
        </div>
      </div>
    </div>
  );
}
