/**
 * Great Projects monument panel for Provinces (`province_window.gd` parity):
 * - Multi-project `< 1/N >` pager focusing one monument at a time
 * - Circular stage medallions (`1..max_stages` + golden `+{R}` refinement badge)
 * - Cancel-first in-place confirmation (`ConfirmInPlace`) for Fund / Pledge / Repair / Refine / Access / Commission
 * - Clamped pledge stepper (`[min_allowed, max_allowed]`) with Earth discount readout
 * - Unbuilt Commission Picker drawer (`commission_own_great_project`)
 * - 100% unobstructed `144px` monument artwork inside 3-band lacquer/brass frame
 */

import { useEffect, useState } from "react";
import type { GreatProjectSummaryDto, ProvinceDetailView } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import {
  PILL_BADGE_STYLE,
  SpiritStoneAmount,
  humanizeSlug,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { UncontrolledTextInput } from "../../input/index.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  GREAT_PROJECT_COMMISSION_CATALOG,
  canRenameGreatProject,
  computeGreatProjectRepairCost,
  computePledgeBounds,
  evaluateGreatProjectAuth,
  maxStagesForKind,
} from "./province_works_logic.js";

function reasonTipSpan(key: string, title: string, reason: string | undefined) {
  return reason !== undefined ? createTooltipTriggerProps<HTMLSpanElement>({ entityKey: key, inlineFallback: buildInlineTooltip(key, title, reason) }) : {};
}

/** Dispatches canonical Great Project gameplay SFX on pledge/fund/repair/refine results (`RC16-8C-P2-03`). */
export function playGreatProjectActionSfx(action: "pledge" | "fund" | "repair" | "refine" | "name", ok: boolean): boolean {
  if (!ok) return playGameSfx("sfx_gp_setback");
  if (action === "pledge" || action === "refine") return playGameSfx("sfx_gp_pledge");
  if (action === "fund" || action === "repair") return playGameSfx("sfx_gp_stage_complete");
  return false;
}

type ExtendedGreatProjectSummaryDto = GreatProjectSummaryDto & {
  readonly public_access?: boolean;
  readonly refinement?: number;
  readonly earth_discount_pct?: number;
};

type ArmedGpAction =
  | { readonly kind: "project"; readonly projectId: string; readonly action: "pledge" | "fund" | "repair" | "refine"; readonly amountLt: number; readonly label: string }
  | { readonly kind: "access"; readonly mode: "public" | "pass"; readonly projectId: string; readonly nextOpen: boolean; readonly label: string; readonly feeLt?: number | null }
  | { readonly kind: "commission"; readonly gpKind: string; readonly name: string; readonly downLt: number };

export interface ProvinceProjectsTabProps {
  readonly province: Omit<ProvinceDetailView, "great_projects"> & {
    readonly great_projects: readonly ExtendedGreatProjectSummaryDto[];
  };
  readonly playerId?: string | null;
  readonly playerLocationId?: string | null;
  readonly playerHomeId?: string | null;
  readonly playerSectId?: string | null;
  readonly playerRank?: string | null;
  readonly playerRankId?: string | null;
  readonly playerBalanceLt?: number | null;
  readonly ownsProvince?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onProjectAction: (projectId: string, action: "pledge" | "fund" | "repair" | "refine", amountLt: number) => void;
  readonly onRenameProject?: (projectId: string, nextName: string) => void;
  readonly onToggleAccess: (projectId: string, open: boolean) => void;
  readonly onToggleVisitorPass?: (projectId: string, active: boolean) => void;
  readonly onCommissionProject?: (placeId: string, gpKind: string) => void;
}

/** Great Projects section with `< 1/N >` pager, stage medallions, clamped pledge stepper, Commission Picker, and Cancel-first confirm. */
export function ProvinceProjectsTab({
  province,
  playerId = null,
  playerLocationId = null,
  playerHomeId = null,
  playerSectId = null,
  playerRank = null,
  playerRankId = null,
  playerBalanceLt = null,
  ownsProvince = false,
  lang,
  busy,
  onProjectAction,
  onRenameProject,
  onToggleAccess,
  onToggleVisitorPass,
  onCommissionProject,
}: ProvinceProjectsTabProps) {
  const [activeIdx, setActiveIdx] = useState(0);
  const [amountDraft, setAmountDraft] = useState<string>("100");
  const [renameDrafts, setRenameDrafts] = useState<Readonly<Record<string, string>>>({});
  const [armed, setArmed] = useState<ArmedGpAction | null>(null);
  const [commissionOpen, setCommissionOpen] = useState(false);
  useModalEscLayer(() => { if (!busy) setArmed(null); }, armed !== null);

  const gpCount = province.great_projects.length;
  const safeIdx = gpCount > 0 ? Math.min(activeIdx, gpCount - 1) : 0;
  const focusedGp = gpCount > 0 ? (province.great_projects[safeIdx] ?? null) : null;

  useEffect(() => {
    setActiveIdx(0);
    setArmed(null);
    setCommissionOpen(false);
  }, [province.province_id]);

  const parsedAmt = Math.floor(Number(amountDraft));
  const pledgeBounds = focusedGp !== null
    ? computePledgeBounds({
        requested: Number.isFinite(parsedAmt) ? parsedAmt : 100,
        poolLt: focusedGp.pool_lt,
        targetCostLt: focusedGp.target_cost_lt,
        playerBalanceLt,
        earthDiscountPct: focusedGp.earth_discount_pct ?? 0,
      })
    : { minAllowed: 100, maxAllowed: 100, remainingLt: 0, earthDiscountPct: 0, clamped: 100, blockedReason: null };
  const effectiveAmt = Math.max(1, pledgeBounds.clamped);
  const cantAfford = playerBalanceLt !== null && playerBalanceLt + 1e-6 < effectiveAmt;
  const homePlace = playerHomeId !== null ? (province.places.find((p) => p.id === playerHomeId) ?? null) : null;
  const homeHasGp = playerHomeId !== null && province.great_projects.some((g) => g.place_id === playerHomeId);
  const commissionBlockedReason =
    playerHomeId === null || homePlace === null
      ? uiText(lang, "Requires a Cave Abode in this province (Grade 4+).", "Cần Động Phủ tại châu này (Cấp 4+).", "需在本州拥有洞府（4级+）。")
      : playerLocationId !== playerHomeId
        ? uiText(lang, "Travel to your Cave Abode before commissioning.", "Hãy về Động Phủ trước khi khởi công.", "请先返回洞府再动工。")
        : homePlace.density < 1.5
          ? uiText(lang, `Abode Qi density ${homePlace.density.toFixed(2)} < 1.50.`, `Linh khí Động Phủ ${homePlace.density.toFixed(2)} < 1.50.`, `洞府灵气 ${homePlace.density.toFixed(2)} < 1.50。`)
          : homeHasGp
            ? uiText(lang, "A Great Project already stands at your Cave Abode.", "Động Phủ đã có Đại Công Trình.", "洞府已存在大工程。")
            : null;

  const stepAmount = (delta: number): void => {
    const next = Math.max(
      pledgeBounds.minAllowed || 1,
      Math.min(Math.max(pledgeBounds.minAllowed || 1, pledgeBounds.maxAllowed || 10000), effectiveAmt + delta),
    );
    setAmountDraft(String(next));
  };

  const commitArmed = (): void => {
    if (armed === null) return;
    const act = armed;
    setArmed(null);
    if (act.kind === "project") {
      setAmountDraft(String(effectiveAmt));
      onProjectAction(act.projectId, act.action, act.amountLt);
    } else if (act.kind === "access") {
      if (act.mode === "pass") onToggleVisitorPass?.(act.projectId, act.nextOpen);
      else onToggleAccess(act.projectId, act.nextOpen);
    } else if (act.kind === "commission" && onCommissionProject !== undefined && playerHomeId !== null) {
      setCommissionOpen(false);
      onCommissionProject(playerHomeId, act.gpKind);
    }
  };

  const renderConfirmInPlace = () =>
    armed !== null ? (
      <div role="alertdialog" data-testid="province-gp-confirm" style={{ padding: "7px 8px", borderRadius: 2, border: "1px solid var(--ttd-cinnabar-light)", backgroundColor: "var(--ttd-row-paper-sel)", display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
        <div style={{ fontWeight: 600 }}>
          {armed.kind === "project"
            ? uiText(lang, `Confirm ${armed.label} (${armed.amountLt > 0 ? `${armed.amountLt.toLocaleString()} LT` : "refinement"})?`, `Xác nhận ${armed.label} (${armed.amountLt > 0 ? `${armed.amountLt.toLocaleString()} LT` : "tinh luyện"})?`, `确认${armed.label}（${armed.amountLt > 0 ? `${armed.amountLt.toLocaleString()} 灵石` : "精炼"}）？`)
            : armed.kind === "access"
              ? armed.mode === "pass"
                ? uiText(lang, `Confirm ${armed.nextOpen ? "enabling" : "disabling"} personal access pass for ${armed.label}${armed.nextOpen && typeof armed.feeLt === "number" && armed.feeLt > 0 ? ` (${Math.round(armed.feeLt).toLocaleString()} LT toll)` : ""}?`, `Xác nhận ${armed.nextOpen ? "bật" : "tắt"} thẻ truy cập cá nhân tại ${armed.label}${armed.nextOpen && typeof armed.feeLt === "number" && armed.feeLt > 0 ? ` (phí ${Math.round(armed.feeLt).toLocaleString()} LT)` : ""}?`, `确认${armed.nextOpen ? "启用" : "停用"}${armed.label}的个人通行证${armed.nextOpen && typeof armed.feeLt === "number" && armed.feeLt > 0 ? `（通行费 ${Math.round(armed.feeLt).toLocaleString()} 灵石）` : ""}？`)
                : uiText(lang, `Confirm changing access for ${armed.label} to ${armed.nextOpen ? "Public Open" : "Restricted"}?`, `Xác nhận đổi quyền truy cập ${armed.label} sang ${armed.nextOpen ? "Mở cửa" : "Hạn chế"}?`, `确认将${armed.label}访问权限更改为${armed.nextOpen ? "开放" : "限制"}？`)
              : uiText(lang, `Commission ${armed.name} with ${armed.downLt.toLocaleString()} LT down payment (10%)?`, `Khởi công ${armed.name} với tiền đặt cọc ${armed.downLt.toLocaleString()} LT (10%)?`, `以 ${armed.downLt.toLocaleString()} 灵石（10%定金）动工兴建${armed.name}？`)}
        </div>
        <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
          <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-gp-confirm-cancel" onClick={() => setArmed(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid="btn-gp-confirm-commit" onClick={commitArmed}>{uiText(lang, "Confirm", "Xác nhận", "确认")}</button>
        </div>
      </div>
    ) : null;

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-projects-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Great Projects", "Đại Công Trình", "大工程")}
        </strong>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          {gpCount > 1 && (
            <div style={{ display: "inline-flex", alignItems: "center", gap: 3 }} data-testid="gp-pager">
              <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px" }} data-testid="gp-pager-prev" aria-label={uiText(lang, "Previous Great Project", "Đại Công Trình trước", "上一个大工程")} onClick={() => { setActiveIdx((safeIdx - 1 + gpCount) % gpCount); setArmed(null); }}>‹</button>
              <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }} data-testid="gp-pager-label">{safeIdx + 1}/{gpCount}</span>
              <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px" }} data-testid="gp-pager-next" aria-label={uiText(lang, "Next Great Project", "Đại Công Trình sau", "下一个大工程")} onClick={() => { setActiveIdx((safeIdx + 1) % gpCount); setArmed(null); }}>›</button>
            </div>
          )}
          <button
            type="button"
            className={commissionOpen ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 7px" }}
            data-testid="btn-gp-open-commission-picker"
            onClick={() => { setCommissionOpen((v) => !v); setArmed(null); }}
          >
            {commissionOpen
              ? uiText(lang, "Close Picker", "Đóng danh mục", "收起目录")
              : uiText(lang, "+ Commission", "+ Khởi công", "+ 动工奇观")}
          </button>
        </div>
      </div>

      {commissionOpen && (
        <div data-testid="gp-commission-picker" style={{ padding: "7px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-parchment-well)", display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Commission Great Project (10% down payment · Abode Grade 4+ · Qi ≥ 1.50)", "Khởi Công Đại Công Trình (cọc 10% · Động Phủ Cấp 4+ · Linh khí ≥ 1.50)", "动工兴建大工程（10%定金 · 洞府4级+ · 灵气 ≥ 1.50）")}
          </div>
          {commissionBlockedReason !== null && (
            <div data-testid="gp-commission-blocked-note" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar-light)", fontWeight: 600 }}>{commissionBlockedReason}</div>
          )}
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5, maxHeight: 220, overflowY: "auto" }}>
            {GREAT_PROJECT_COMMISSION_CATALOG.map((spec) => {
              const downLt = Math.max(1, Math.round(spec.baseCostLt * 0.1));
              const affordable = playerBalanceLt === null || playerBalanceLt + 1e-6 >= downLt;
              const name = uiText(lang, spec.en, spec.vi, spec.zh);
              const perk = uiText(lang, spec.perkEn, spec.perkVi, spec.perkZh);
              return (
                <div key={spec.kind} data-testid={`gp-commission-opt-${spec.kind}`} style={{ ...PANEL_CARD_STYLE, padding: "5px 6px", gap: 4 }}>
                  <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
                    <img src={resolveGreatProjectArt(spec.kind, 1)} alt={name} width={44} height={30} style={{ width: 44, height: 30, objectFit: "cover", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", flexShrink: 0 }} />
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-xs)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{spec.maxStages} {uiText(lang, "stages", "bậc", "阶")} · {spec.baseSeasons}s · {perk}</div>
                    </div>
                  </div>
                  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
                    <SpiritStoneAmount amount={downLt} size={13} />
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || !affordable || onCommissionProject === undefined || commissionBlockedReason !== null} data-testid={`btn-gp-commission-${spec.kind}`} onClick={() => setArmed({ kind: "commission", gpKind: spec.kind, name, downLt })}>
                      {uiText(lang, "Select", "Chọn", "择建")}
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
          {armed?.kind === "commission" && renderConfirmInPlace()}
        </div>
      )}

      {focusedGp === null ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No great monuments stand in this province yet. Open Commission above to plan a new monument.", "Châu quận này chưa có đại công trình. Mở danh mục Khởi công ở trên để hoạch định.", "本州暂无大工程。可点击上方动工奇观筹划兴建。")}
        </div>
      ) : (() => {
        const gp = focusedGp;
        const pct = gp.target_cost_lt > 0 ? Math.min(100, (gp.pool_lt / gp.target_cost_lt) * 100) : 0;
        const artUrl = resolveGreatProjectArt(gp.kind || gp.id, gp.stage);
        const maxStages = maxStagesForKind(gp.kind);
        const medallionCount = Number.isFinite(maxStages) ? maxStages : Math.max(3, gp.stage);
        const refinement = typeof gp.refinement === "number" ? Math.max(0, Math.trunc(gp.refinement)) : 0;
        const needsRepair =
          typeof gp.needs_repair === "boolean"
            ? gp.needs_repair
            : gp.standing_state.toLowerCase() !== "intact";
        const canRefineMonument =
          !needsRepair &&
          gp.standing_state === "intact" &&
          gp.stage >= maxStages &&
          gp.target_cost_lt <= 0;
        const repairAmt = computeGreatProjectRepairCost(gp, effectiveAmt);
        const cantAffordRepair = playerBalanceLt !== null && playerBalanceLt + 1e-6 < repairAmt;
        const { canContribute, canManageAccess } = evaluateGreatProjectAuth(gp, {
          playerId,
          playerLocationId,
          playerHomeId,
          playerSectId,
          playerRank,
          playerRankId,
          ownsProvince,
        });
        const canRename = canRenameGreatProject(gp, {
          playerId,
          playerHomeId,
          playerSectId,
          playerRank,
          playerRankId,
        });
        const renameDraft = renameDrafts[gp.id] ?? gp.name;
        const trimmedRename = renameDraft.trim();
        const contributeBlockedTip = !canContribute
          ? uiText(lang, "Travel to this project's site, own it, or belong to its founding sect to fund, pledge, or repair.", "Hãy tới địa điểm công trình, làm chủ sở hữu hoặc thuộc tông môn sáng lập để góp vốn/tu sửa.", "须身处工程所在地、为工程主人或隶属创建宗门方可资助、认捐或修缮。")
          : cantAfford
            ? uiText(lang, `Insufficient Linh Thạch (min ${pledgeBounds.minAllowed} LT).`, `Không đủ Linh Thạch (tối thiểu ${pledgeBounds.minAllowed} LT).`, `灵石不足（最低 ${pledgeBounds.minAllowed} 灵石）。`)
            : undefined;
        const accessBlockedTip = !canManageAccess
          ? uiText(lang, "Only the project owner or an Elder/Vice Head/Supreme Elder/Sect Head of the governing or founding sect may toggle access.", "Chỉ chủ sở hữu hoặc Trưởng Lão/Phó Tông Chủ/Thái Thượng/Tông Chủ tông môn quản lý mới được đổi quyền truy cập.", "仅工程主人或管辖/创建宗门的长老、副宗主、太上长老、宗主可调整开放权限。")
          : undefined;

        return (
          <article key={gp.id} style={{ ...PANEL_CARD_STYLE, padding: 0, overflow: "hidden" }} data-testid={`province-gp-${gp.id}`}>
            {/* Band 1: Lacquer Title Header Bar + Stage Medallions */}
            <div style={{ display: "flex", flexDirection: "column", gap: 4, padding: "5px 8px", backgroundColor: "var(--ttd-lacquer-header)", borderBottom: "1px solid var(--ttd-brass-line)" }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {gp.name}
                </strong>
                <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-text)", borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, `Stage ${gp.stage}/${maxStages}`, `Bậc ${gp.stage}/${maxStages}`, `第${gp.stage}/${maxStages}阶`)} · {humanizeSlug(gp.standing_state)}
                </span>
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }} data-testid="gp-stage-medallions">
                {Array.from({ length: medallionCount }, (_, idx) => {
                  const stNum = idx + 1;
                  const reached = gp.stage >= stNum;
                  return (
                    <span
                      key={stNum}
                      data-testid={`gp-stage-medallion-${stNum}`}
                      style={{
                        width: 20,
                        height: 20,
                        borderRadius: "50%",
                        display: "inline-flex",
                        alignItems: "center",
                        justifyContent: "center",
                        fontSize: "var(--ttd-text-xs)",
                        fontWeight: 700,
                        border: `1.5px solid ${reached ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
                        backgroundColor: reached ? "var(--ttd-tab-active-bg)" : "var(--ttd-lacquer-deep)",
                        color: reached ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)",
                      }}
                    >
                      {stNum}
                    </span>
                  );
                })}
                <span
                  data-testid="gp-refinement-medallion"
                  style={{
                    padding: "0 6px",
                    height: 20,
                    borderRadius: 10,
                    display: "inline-flex",
                    alignItems: "center",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                    border: `1.5px solid ${refinement > 0 ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
                    backgroundColor: refinement > 0 ? "var(--ttd-crimson-lacquer)" : "var(--ttd-lacquer-deep)",
                    color: refinement > 0 ? "var(--ttd-gold-tab)" : "var(--ttd-gold-text)",
                  }}
                >
                  +{refinement}R
                </span>
              </div>
            </div>

            {/* Band 2: 100% Unobstructed 144px Monument Painting */}
            <div style={{ height: 144, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)", borderBottom: "1px solid var(--ttd-brass-line)" }}>
              <img src={artUrl} alt={`${gp.name} Stage ${gp.stage}`} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 40%", display: "block" }} />
            </div>

            {/* Band 3: Pool Progress, Clamped Pledge Stepper & Cancel-First Confirm Controls */}
            <div style={{ padding: "7px 8px", display: "flex", flexDirection: "column", gap: 6 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Treasury Pool", "Quỹ công trình", "工程池")}</span>
                <strong style={{ color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                  <SpiritStoneAmount amount={gp.pool_lt} size={14} /> / <SpiritStoneAmount amount={gp.target_cost_lt} size={14} /> ({pct.toFixed(0)}%)
                </strong>
              </div>
              <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
                <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-jade)" }} />
              </div>

              {/* Clamped Pledge Stepper (`[min_allowed, max_allowed]`) */}
              <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }} data-testid="province-gp-pledge-stepper">
                <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={busy} onClick={() => stepAmount(-100)}>-100</button>
                <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={busy} onClick={() => stepAmount(-10)}>-10</button>
                <input
                  type="number"
                  min={Math.max(1, pledgeBounds.minAllowed)}
                  max={Math.max(1, pledgeBounds.maxAllowed)}
                  value={amountDraft}
                  className="ttd-input"
                  style={{ flex: "none", width: 76, textAlign: "right" }}
                  data-testid="province-gp-amount-input"
                  onChange={(ev) => setAmountDraft(ev.target.value)}
                  onBlur={() => setAmountDraft(String(effectiveAmt))}
                />
                <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={busy} onClick={() => stepAmount(10)}>+10</button>
                <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={busy} onClick={() => stepAmount(100)}>+100</button>
                <span style={{ color: "var(--ttd-ink-muted)", marginLeft: "auto" }}>
                  [{pledgeBounds.minAllowed.toLocaleString()}–{Math.max(pledgeBounds.minAllowed, pledgeBounds.maxAllowed).toLocaleString()} LT]
                  {pledgeBounds.earthDiscountPct > 0 ? ` · Earth -${pledgeBounds.earthDiscountPct}%` : ""}
                </span>
              </div>

              <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
                <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-fund:${gp.id}`, uiText(lang, "Fund Great Project", "Góp vốn Đại Công Trình", "资助大工程"), contributeBlockedTip)}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || !canContribute || cantAfford}
                    data-testid={`btn-gp-fund-${gp.id}`}
                    onClick={() => setArmed({ kind: "project", projectId: gp.id, action: "fund", amountLt: effectiveAmt, label: uiText(lang, `Fund ${gp.name}`, `Góp vốn ${gp.name}`, `资助${gp.name}`) })}
                  >
                    {uiText(lang, `Fund ${effectiveAmt} LT`, `Góp ${effectiveAmt} LT`, `资助 ${effectiveAmt} 灵石`)}
                  </button>
                </span>
                <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-pledge:${gp.id}`, uiText(lang, "Pledge Great Project", "Cam kết Đại Công Trình", "认捐大工程"), contributeBlockedTip)}>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    disabled={busy || !canContribute || cantAfford}
                    data-testid={`btn-gp-pledge-${gp.id}`}
                    onClick={() => setArmed({ kind: "project", projectId: gp.id, action: "pledge", amountLt: effectiveAmt, label: uiText(lang, `Pledge to ${gp.name}`, `Cam kết cho ${gp.name}`, `认捐${gp.name}`) })}
                  >
                    {uiText(lang, `Pledge ${effectiveAmt} LT`, `Cam kết ${effectiveAmt} LT`, `认捐 ${effectiveAmt} 灵石`)}
                  </button>
                </span>
                <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-repair:${gp.id}`, uiText(lang, "Repair Great Project", "Tu sửa Đại Công Trình", "修缮大工程"), !needsRepair ? uiText(lang, "Project is intact and does not need repair.", "Công trình còn nguyên vẹn.", "工程完好无损。") : contributeBlockedTip)}>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    disabled={busy || !canContribute || !needsRepair || cantAffordRepair}
                    data-testid={`btn-gp-repair-${gp.id}`}
                    onClick={() => setArmed({ kind: "project", projectId: gp.id, action: "repair", amountLt: repairAmt, label: uiText(lang, `Repair ${gp.name}`, `Tu sửa ${gp.name}`, `修缮${gp.name}`) })}
                  >
                    {uiText(lang, `Repair ${repairAmt} LT`, `Tu sửa ${repairAmt} LT`, `修缮 ${repairAmt} 灵石`)}
                  </button>
                </span>
                {canRefineMonument && (
                  <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-refine:${gp.id}`, uiText(lang, "Refine Monument", "Tinh luyện Kỳ Quan", "精炼奇观"), !canContribute ? contributeBlockedTip : undefined)}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || !canContribute}
                      data-testid={`btn-gp-refine-${gp.id}`}
                      onClick={() => setArmed({ kind: "project", projectId: gp.id, action: "refine", amountLt: 0, label: uiText(lang, `Refine ${gp.name}`, `Tinh luyện ${gp.name}`, `精炼${gp.name}`) })}
                    >
                      {uiText(lang, "Refine", "Tinh luyện", "精炼")}
                    </button>
                  </span>
                )}
                {canManageAccess ? (
                  <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-access:${gp.id}`, uiText(lang, "Owner Public Access", "Quyền Mở Cửa Công Cộng", "开放访问权限"), accessBlockedTip)}>
                    <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-gp-access-${gp.id}`} onClick={() => setArmed({ kind: "access", mode: "public", projectId: gp.id, nextOpen: !(gp.public_access ?? false), label: gp.name })}>
                      {gp.public_access === true ? uiText(lang, "Public: Open (Close)", "Công cộng: Mở (Đóng)", "公开访问：开启（关闭）") : uiText(lang, "Public: Closed (Open)", "Công cộng: Đóng (Mở)", "公开访问：关闭（开启）")}
                    </button>
                  </span>
                ) : (() => {
                  const feeLt = typeof gp.access_fee_lt === "number" && Number.isFinite(gp.access_fee_lt) && gp.access_fee_lt > 0 ? Math.round(gp.access_fee_lt) : 0;
                  const isSectMember = playerSectId !== null && playerSectId.length > 0 && (ownsProvince || gp.founder_sect_id === playerSectId);
                  const cantAffordToll = gp.player_pass_active !== true && feeLt > 0 && playerBalanceLt !== null && playerBalanceLt + 1e-6 < feeLt;
                  const closedToVisitor = gp.player_pass_active !== true && gp.public_access === false && !isSectMember;
                  const passBlockedTip = closedToVisitor
                    ? uiText(lang, "Public access is closed to outside visitors.", "Công trình đóng cửa với khách ngoài tông môn.", "此奇观未对外来访客开放。")
                    : cantAffordToll
                      ? uiText(lang, `Requires ${feeLt.toLocaleString()} LT access toll.`, `Cần ${feeLt.toLocaleString()} LT phí truy cập.`, `需支付 ${feeLt.toLocaleString()} 灵石通行费。`)
                      : undefined;
                  return (
                    <span data-testid={`gp-visitor-access-note-${gp.id}`} style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: gp.public_access === true ? "var(--ttd-jade)" : "var(--ttd-ink-muted)", padding: "2px 6px" }}>
                      <span>{gp.public_access === true ? uiText(lang, "Public: Open", "Công cộng: Mở", "公开：开放") : uiText(lang, "Public: Closed", "Công cộng: Đóng", "公开：关闭")}</span>
                      {feeLt > 0 && (
                        <span data-testid={`gp-access-fee-${gp.id}`} style={{ color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                          · {uiText(lang, `Toll ${feeLt} LT`, `Phí ${feeLt} LT`, `费 ${feeLt} 灵石`)}
                        </span>
                      )}
                      <span data-testid={`gp-visitor-pass-status-${gp.id}`} style={{ fontWeight: 700, color: gp.player_pass_active === true ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
                        · {gp.player_pass_active === true ? uiText(lang, "Personal Pass: Active", "Thẻ cá nhân: Đang mở", "个人通行：生效") : uiText(lang, "Personal Pass: Inactive", "Thẻ cá nhân: Chưa có", "个人通行：未启用")}
                      </span>
                      <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-pass:${gp.id}`, uiText(lang, "Visitor Access Pass", "Thẻ Truy Cập", "个人通行证"), passBlockedTip)}>
                        <button type="button" className="ttd-wood-btn" disabled={busy || closedToVisitor || cantAffordToll || onToggleVisitorPass === undefined} data-testid={`btn-gp-pass-${gp.id}`} onClick={() => setArmed({ kind: "access", mode: "pass", projectId: gp.id, nextOpen: !(gp.player_pass_active === true), label: gp.name, feeLt })}>
                          {gp.player_pass_active === true ? uiText(lang, "Disable Pass", "Tắt thẻ", "停用通行") : feeLt > 0 ? uiText(lang, `Enable Pass (${feeLt} LT)`, `Bật thẻ (${feeLt} LT)`, `启用通行 (${feeLt} 灵石)`) : uiText(lang, "Enable Pass", "Bật thẻ", "启用通行")}
                        </button>
                      </span>
                    </span>
                  );
                })()}
              </div>

              {armed !== null && armed.kind !== "commission" && renderConfirmInPlace()}

              {canRename && onRenameProject !== undefined && (
                <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}>
                  <UncontrolledTextInput
                    key={gp.id}
                    maxLengthCommit={60}
                    syncValue={renameDraft}
                    disabled={busy}
                    className="ttd-input"
                    style={{ flex: 1, minWidth: 140, fontSize: "var(--ttd-text-xs)" }}
                    ariaLabel={uiText(lang, "Rename Great Project", "Đổi tên Đại Công Trình", "重命名大工程")}
                    data-testid={`province-gp-rename-input-${gp.id}`}
                    onRawInput={(raw) => setRenameDrafts((prev) => ({ ...prev, [gp.id]: raw }))}
                  />
                  <button type="button" className="ttd-wood-btn" disabled={busy || trimmedRename.length === 0 || trimmedRename === gp.name} data-testid={`btn-gp-rename-${gp.id}`} onClick={() => onRenameProject(gp.id, trimmedRename)}>
                    {uiText(lang, "Rename", "Đổi tên", "更名")}
                  </button>
                </div>
              )}
            </div>
          </article>
        );
      })()}
    </section>
  );
}
