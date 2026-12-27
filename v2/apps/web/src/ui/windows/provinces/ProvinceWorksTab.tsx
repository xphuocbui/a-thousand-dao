/**
 * Buildings, Great Projects & EU4 `WorksWing` sub-components for Provinces (`V15`).
 *
 * Keeps Great Project `144px` panoramic monument artwork 100% unobstructed inside
 * a 3-band monument frame (stage pill in top lacquer header bar, fixing `PR-09`)
 * and preserves all building/GP authority, `#idx` normalization, repair & rename guards.
 */

import { useState } from "react";
import type { GreatProjectSummaryDto, ProvinceDetailView } from "@ttd/bridge-types";
import { playGameSfx } from "../../../audio/ui_cues.js";
import {
  InlineSymbol,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  humanizeSlug,
  resolveBuildingIcon,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { isSectGreatProjectLeaderRank } from "../sect/sect_helpers.js";
import { canRenameGreatProject } from "./province_works_logic.js";

function reasonTipSpan(key: string, title: string, reason: string | undefined) {
  return reason !== undefined
    ? createTooltipTriggerProps<HTMLSpanElement>({
        entityKey: key,
        inlineFallback: buildInlineTooltip(key, title, reason),
      })
    : {};
}

export { canRenameGreatProject };

/** Strips `#idx` array-encoding suffix from provincial building IDs (`IC-W15-M4-05`, `RC15-8C-P1-05`). */
export function normalizeProvinceBuildingWorkId(rawId: string): string {
  return rawId.trim().replace(/#\d+$/, "");
}

/**
 * Evaluates exact Great Project contribute & access-toggle authority (`RC15-8C-P1-05`, `IC-W15-M4-05`):
 * - `canContribute` matches Rust `story_life.rs:82-98`: at GP site, home at GP site, personal owner, or founding sect member.
 * - `canManageAccess` matches Rust `world_misc_travel.rs:404-420`: personal owner OR `tong_chu|pho_tong_chu|thai_thuong|truong_lao` of governing/founding sect.
 */
export function evaluateGreatProjectAuth(
  gp: Pick<GreatProjectSummaryDto, "place_id" | "owner_player_id" | "founder_sect_id">,
  ctx: {
    readonly playerId: string | null;
    readonly playerLocationId: string | null;
    readonly playerHomeId: string | null;
    readonly playerSectId: string | null;
    readonly playerRank: string | null;
    readonly playerRankId?: string | null;
    readonly ownsProvince: boolean;
  },
): { readonly canContribute: boolean; readonly canManageAccess: boolean } {
  const gpPlace = (gp.place_id ?? "").trim();
  const isPersonalOwner =
    ctx.playerId !== null &&
    ctx.playerId.trim().length > 0 &&
    (gp.owner_player_id ?? null) === ctx.playerId;
  const isFounderSectMember =
    ctx.playerSectId !== null &&
    ctx.playerSectId.trim().length > 0 &&
    (gp.founder_sect_id ?? null) === ctx.playerSectId;
  const atGpPlace = gpPlace.length > 0 && ctx.playerLocationId !== null && ctx.playerLocationId === gpPlace;
  const homeAtGpPlace = gpPlace.length > 0 && ctx.playerHomeId !== null && ctx.playerHomeId === gpPlace;
  const canContribute = atGpPlace || homeAtGpPlace || isPersonalOwner || isFounderSectMember;
  const isGpLeader = isSectGreatProjectLeaderRank(ctx.playerRank, ctx.playerRankId);
  const canManageAccess = isPersonalOwner || (isGpLeader && (ctx.ownsProvince || isFounderSectMember));
  return { canContribute, canManageAccess };
}

/** Exact stage counts per monument kind from `assets/data/great_projects.json` (`IC-W18-M3-04`). */
export const GREAT_PROJECT_MAX_STAGES: Readonly<Record<string, number>> = {
  tinh_that: 2,
  dan_lo: 3,
  linh_dien: 3,
  linh_mach_cu: 3,
  tang_kinh_cac: 3,
  hai_de: 4,
  ho_thanh_dai_tran: 4,
  thien_the: 4,
  thuong_hoi_quan: 4,
  tu_linh_dai_tran: 5,
};

/** Returns the maximum stage count for a Great Project kind. */
export function maxStagesForKind(kind: string): number {
  return GREAT_PROJECT_MAX_STAGES[kind.trim().toLowerCase()] ?? Number.POSITIVE_INFINITY;
}

/** Dispatches canonical Great Project gameplay SFX on pledge/fund/repair/refine results (`RC16-8C-P2-03`). */
export function playGreatProjectActionSfx(
  action: "pledge" | "fund" | "repair" | "refine" | "name",
  ok: boolean,
): boolean {
  if (!ok) return playGameSfx("sfx_gp_setback");
  if (action === "pledge" || action === "refine") return playGameSfx("sfx_gp_pledge");
  if (action === "fund" || action === "repair") return playGameSfx("sfx_gp_stage_complete");
  return false;
}

export interface ProvinceBuildingsTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canFund: boolean;
  readonly fundDisabledReason: string | null;
  readonly onFundBuilding: (buildingId: string) => void;
}

/** Provincial buildings grid with painted icons and live `fund_building` triggers. */
export function ProvinceBuildingsTab({
  province,
  lang,
  busy,
  canFund,
  fundDisabledReason,
  onFundBuilding,
}: ProvinceBuildingsTabProps) {
  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-buildings-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/scripture_pavilion.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Provincial Buildings", "Kiến Trúc Châu Quận", "州府建筑")}
        </strong>
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        <span style={SUBTLE_LABEL_STYLE} data-testid="province-building-slots">
          {province.slots_cap > 0 ? `${province.slots_used} / ${province.slots_cap}` : province.buildings.length}
        </span>
      </div>
      {!canFund && fundDisabledReason !== null && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="province-fund-guard">
          {fundDisabledReason}
        </div>
      )}

      {province.buildings.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No constructed works recorded in this province.", "Chưa có kiến trúc nào tại châu quận này.", "本州暂无已建工程。")}
        </div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
          {province.buildings.map((b) => (
            <article key={b.id} style={PANEL_CARD_STYLE} data-testid={`province-building-${b.id}`}>
              <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <div style={{ width: 40, height: 40, borderRadius: 2, flexShrink: 0, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)", display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
                  <img src={resolveBuildingIcon(b.id)} alt={b.name} width={34} height={34} style={{ width: 34, height: 34, objectFit: "contain" }} />
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 600, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {b.name}
                  </div>
                  <span style={{ ...PILL_BADGE_STYLE, marginTop: 2 }}>
                    {uiText(lang, `Lv.${b.level}`, `Cấp ${b.level}`, `${b.level}级`)}
                  </span>
                </div>
              </div>
              <span
                style={{ display: "flex" }}
                {...reasonTipSpan(
                  `ui:prov:fund:${b.id}`,
                  uiText(lang, "Fund Work", "Góp vốn", "资助工程"),
                  !canFund && fundDisabledReason !== null ? fundDisabledReason : undefined,
                )}
              >
                <button
                  type="button"
                  className="ttd-wood-btn"
                  style={{ width: "100%" }}
                  disabled={busy || !canFund}
                  onClick={() => onFundBuilding(b.id)}
                >
                  <InlineSymbol id="linh_thach" size={14} />
                  {uiText(lang, "Fund Work", "Góp vốn", "资助工程")}
                </button>
              </span>
            </article>
          ))}
        </div>
      )}

      {province.buildable_kinds.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 6, paddingTop: 6, borderTop: "1px solid var(--ttd-sepia-line)" }} data-testid="province-buildable-section">
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Construct New Building", "Khởi Công Kiến Trúc Mới", "兴建新建筑")}
            </strong>
            <span style={SUBTLE_LABEL_STYLE}>
              {uiText(lang, `Slots ${province.slots_used}/${province.slots_cap}`, `Ô ${province.slots_used}/${province.slots_cap}`, `槽位 ${province.slots_used}/${province.slots_cap}`)}
            </span>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            {province.buildable_kinds.map((entry) => {
              const slotFull = province.slots_cap > 0 && province.slots_used >= province.slots_cap;
              const prereqBlocked = entry.prereq !== null && entry.prereq !== undefined && entry.prereq.trim().length > 0 && !entry.prereq_met;
              const buildDisabled = busy || !canFund || !entry.can_build;
              const buildTip = !canFund && fundDisabledReason !== null
                ? fundDisabledReason
                : prereqBlocked
                  ? uiText(lang, `Requires ${humanizeSlug(entry.prereq ?? "")}.`, `Cần kiến trúc ${humanizeSlug(entry.prereq ?? "")}.`, `需前置建筑：${humanizeSlug(entry.prereq ?? "")}。`)
                  : slotFull
                    ? uiText(lang, "All provincial building slots are occupied.", "Đã hết ô xây dựng của châu quận.", "州府建筑槽位已满。")
                    : !entry.can_build
                      ? uiText(lang, "Cannot construct this building right now.", "Hiện chưa đủ điều kiện khởi công.", "暂不可兴建此建筑。")
                      : undefined;
              return (
                <article key={entry.id} style={PANEL_CARD_STYLE} data-testid={`province-buildable-${entry.id}`}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <div style={{ width: 36, height: 36, borderRadius: 2, flexShrink: 0, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)", display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
                      <img src={resolveBuildingIcon(entry.id)} alt={entry.name} width={30} height={30} style={{ width: 30, height: 30, objectFit: "contain" }} />
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 600, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {entry.name}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                        <SpiritStoneAmount amount={entry.cost_lt} size={14} />
                        {entry.prereq !== null && entry.prereq !== undefined && entry.prereq.trim().length > 0 && (
                          <span style={{ color: entry.prereq_met ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
                            {" · "}
                            {humanizeSlug(entry.prereq)}
                          </span>
                        )}
                      </div>
                    </div>
                  </div>
                  <span
                    style={{ display: "flex" }}
                    {...reasonTipSpan(
                      `ui:prov:construct:${entry.id}`,
                      uiText(lang, "Construct (Lv.1)", "Khởi công (Cấp 1)", "兴建 (1级)"),
                      buildTip,
                    )}
                  >
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      style={{ width: "100%" }}
                      disabled={buildDisabled}
                      data-testid={`btn-province-construct-${entry.id}`}
                      onClick={() => onFundBuilding(entry.id)}
                    >
                      {uiText(lang, "Construct (Lv.1)", "Khởi công (Cấp 1)", "兴建 (1级)")}
                    </button>
                  </span>
                </article>
              );
            })}
          </div>
        </div>
      )}
    </section>
  );
}

type ExtendedGreatProjectSummaryDto = GreatProjectSummaryDto & {
  readonly public_access?: boolean;
};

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
}

/** Great Projects section with 3-band unobstructed `144px` monument artwork (`PR-09`). */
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
}: ProvinceProjectsTabProps) {
  const [amountDraft, setAmountDraft] = useState<string>("100");
  const [renameDrafts, setRenameDrafts] = useState<Readonly<Record<string, string>>>({});
  const parsedAmt = Math.floor(Number(amountDraft));
  const effectiveAmt = Number.isFinite(parsedAmt) && parsedAmt >= 1 ? parsedAmt : 1;
  const cantAfford = playerBalanceLt !== null && playerBalanceLt + 1e-6 < effectiveAmt;

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-projects-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Great Projects", "Đại Công Trình", "大工程")}
        </strong>
        {province.great_projects.length > 0 && (
          <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Amount (LT):", "Số LT:", "金额：")}</span>
            <input
              type="number"
              min={1}
              value={amountDraft}
              className="ttd-input"
              style={{ flex: "none", width: 82 }}
              data-testid="province-gp-amount-input"
              onChange={(ev) => setAmountDraft(ev.target.value)}
              onBlur={() => setAmountDraft(String(effectiveAmt))}
            />
          </label>
        )}
      </div>

      {province.great_projects.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No great monuments stand in this province.", "Châu quận này chưa có đại công trình.", "本州暂无大工程。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {province.great_projects.map((gp) => {
            const pct = gp.target_cost_lt > 0 ? Math.min(100, (gp.pool_lt / gp.target_cost_lt) * 100) : 0;
            const artUrl = resolveGreatProjectArt(gp.kind || gp.id, gp.stage);
            const needsRepair =
              typeof gp.needs_repair === "boolean"
                ? gp.needs_repair
                : gp.standing_state.toLowerCase() !== "intact";
            const canRefineMonument =
              !needsRepair &&
              gp.standing_state === "intact" &&
              gp.stage >= maxStagesForKind(gp.kind) &&
              gp.target_cost_lt <= 0;
            const repairAmt = effectiveAmt;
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
                ? uiText(lang, "Insufficient Linh Thạch for this amount.", "Không đủ Linh Thạch cho số lượng này.", "灵石不足。")
                : undefined;
            const accessBlockedTip = !canManageAccess
              ? uiText(lang, "Only the project owner or an Elder/Vice Head/Supreme Elder/Sect Head of the governing or founding sect may toggle access.", "Chỉ chủ sở hữu hoặc Trưởng Lão/Phó Tông Chủ/Thái Thượng/Tông Chủ tông môn quản lý mới được đổi quyền truy cập.", "仅工程主人或管辖/创建宗门的长老、副宗主、太上长老、宗主可调整开放权限。")
              : undefined;

            return (
              <article key={gp.id} style={{ ...PANEL_CARD_STYLE, padding: 0, overflow: "hidden" }} data-testid={`province-gp-${gp.id}`}>
                {/* Band 1: Lacquer Title Header Bar (Stage Pill sits here — never overlays art!) */}
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, padding: "5px 8px", backgroundColor: "var(--ttd-lacquer-header)", borderBottom: "1px solid var(--ttd-brass-line)" }}>
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {gp.name}
                  </strong>
                  <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-text)", borderColor: "var(--ttd-brass-bright)" }}>
                    {uiText(lang, `Stage ${gp.stage}`, `Giai đoạn ${gp.stage}`, `第${gp.stage}阶`)} · {humanizeSlug(gp.standing_state)}
                  </span>
                </div>

                {/* Band 2: 100% Unobstructed 144px Monument Painting (`PR-09`, `W21-12-04`) */}
                <div style={{ height: 144, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)", borderBottom: "1px solid var(--ttd-brass-line)" }}>
                  <img src={artUrl} alt={`${gp.name} Stage ${gp.stage}`} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 40%", display: "block" }} />
                </div>

                {/* Band 3: Pool Progress & Controls */}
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

                  <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
                    <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-fund:${gp.id}`, uiText(lang, "Fund Great Project", "Góp vốn Đại Công Trình", "资助大工程"), contributeBlockedTip)}>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={busy || !canContribute || cantAfford}
                        onClick={() => { setAmountDraft(String(effectiveAmt)); onProjectAction(gp.id, "fund", effectiveAmt); }}
                      >
                        {uiText(lang, `Fund ${effectiveAmt} LT`, `Góp ${effectiveAmt} LT`, `资助 ${effectiveAmt} 灵石`)}
                      </button>
                    </span>
                    <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-pledge:${gp.id}`, uiText(lang, "Pledge Great Project", "Cam kết Đại Công Trình", "认捐大工程"), contributeBlockedTip)}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busy || !canContribute || cantAfford}
                        onClick={() => { setAmountDraft(String(effectiveAmt)); onProjectAction(gp.id, "pledge", effectiveAmt); }}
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
                        onClick={() => { setAmountDraft(String(repairAmt)); onProjectAction(gp.id, "repair", repairAmt); }}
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
                          onClick={() => onProjectAction(gp.id, "refine", 0)}
                        >
                          {uiText(lang, "Refine", "Tinh luyện", "精炼")}
                        </button>
                      </span>
                    )}
                    {canManageAccess && (
                      <span style={{ display: "inline-flex" }} {...reasonTipSpan(`ui:prov:gp-access:${gp.id}`, uiText(lang, "Access Control", "Quyền truy cập", "访问权限"), accessBlockedTip)}>
                        <button
                          type="button"
                          className="ttd-wood-btn"
                          disabled={busy}
                          data-testid={`btn-gp-access-${gp.id}`}
                          onClick={() => onToggleAccess(gp.id, !(gp.public_access ?? false))}
                        >
                          {gp.public_access === true
                            ? uiText(lang, "Restrict Access", "Đóng cửa", "限制开放")
                            : uiText(lang, "Open Access", "Mở cửa", "开放访问")}
                        </button>
                      </span>
                    )}
                  </div>

                  {canRename && onRenameProject !== undefined && (
                    <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}>
                      <input
                        type="text"
                        maxLength={60}
                        value={renameDraft}
                        disabled={busy}
                        className="ttd-input"
                        style={{ flex: 1, minWidth: 140, fontSize: "var(--ttd-text-xs)" }}
                        aria-label={uiText(lang, "Rename Great Project", "Đổi tên Đại Công Trình", "重命名大工程")}
                        data-testid={`province-gp-rename-input-${gp.id}`}
                        onChange={(ev) => setRenameDrafts((prev) => ({ ...prev, [gp.id]: ev.currentTarget.value }))}
                      />
                      <button type="button" className="ttd-wood-btn" disabled={busy || trimmedRename.length === 0 || trimmedRename === gp.name} data-testid={`btn-gp-rename-${gp.id}`} onClick={() => onRenameProject(gp.id, trimmedRename)}>
                        {uiText(lang, "Rename", "Đổi tên", "更名")}
                      </button>
                    </div>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}

/** Composite EU4 right-side `WorksWing` (`348px`) combining Great Projects, Buildings, and 2x3 Province Values. */
export function ProvinceWorksWing(
  props: ProvinceBuildingsTabProps & ProvinceProjectsTabProps,
) {
  const { province, lang } = props;
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="province-works-wing">
      <ProvinceProjectsTab {...props} />
      <ProvinceBuildingsTab {...props} />
      <section className="ttd-v1-inset" style={{ padding: "7px 9px", display: "flex", flexDirection: "column", gap: 6 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
          {uiText(lang, "Province Values", "Chỉ Số Châu Quận", "州府数值")}
        </strong>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5, fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
          <div style={{ padding: "4px 6px", backgroundColor: "var(--ttd-parchment-base)", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", alignItems: "center", gap: 6 }}>
            <InlineSymbol id="prov_pop" size={16} />
            <div>
              <div style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Population", "Dân số", "人口")}</div>
              <strong>{formatNum(province.population, 0)}</strong>
            </div>
          </div>
          <div style={{ padding: "4px 6px", backgroundColor: "var(--ttd-parchment-base)", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", alignItems: "center", gap: 6 }}>
            <InlineSymbol id="prov_dev" size={16} />
            <div>
              <div style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Infrastructure", "Hạ tầng", "基建")}</div>
              <strong>{formatNum(province.infra, 2)}</strong>
            </div>
          </div>
          <div style={{ padding: "4px 6px", backgroundColor: "var(--ttd-parchment-base)", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", alignItems: "center", gap: 6 }}>
            <InlineSymbol id="linh_thach" size={16} />
            <div>
              <div style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Tax Base", "Thuế sản", "税基")}</div>
              <strong><SpiritStoneAmount amount={province.tax_base} size={14} mode="text_only" /></strong>
            </div>
          </div>
          <div style={{ padding: "4px 6px", backgroundColor: "var(--ttd-parchment-base)", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", display: "flex", alignItems: "center", gap: 6 }}>
            <InlineSymbol id="bubble_work" size={16} />
            <div>
              <div style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Building Slots", "Ô kiến trúc", "建筑槽")}</div>
              <strong>{province.slots_used} / {province.slots_cap}</strong>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
