/**
 * Buildings & Great Projects sub-tabs for the Song-Ming Provinces panel.
 *
 * Fixes RC08-P1-37 (disables `Repair` on intact projects, adds custom LT amount input
 * with balance guard, wires `toggle_great_project_access`), and adds inline `zh_CN`.
 */

import { useState } from "react";
import type { GreatProjectSummaryDto, ProvinceDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  humanizeSlug,
  resolveBuildingIcon,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { isSectGreatProjectLeaderRank } from "../sect/sect_helpers.js";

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

export interface ProvinceBuildingsTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canFund: boolean;
  readonly fundDisabledReason: string | null;
  readonly onFundBuilding: (buildingId: string) => void;
}

/** Provincial buildings grid with painted building icons and live `fund_building` triggers. */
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
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/scripture_pavilion.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Provincial Buildings", "Kiến Trúc Châu Quận", "州府建筑")}
        </strong>
        <span style={SUBTLE_LABEL_STYLE}>{province.buildings.length}</span>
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
                <div
                  style={{
                    width: 40,
                    height: 40,
                    borderRadius: 4,
                    flexShrink: 0,
                    border: "1px solid var(--ttd-brass-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    overflow: "hidden",
                  }}
                >
                  <img
                    src={resolveBuildingIcon(b.id)}
                    alt={b.name}
                    width={34}
                    height={34}
                    style={{ width: 34, height: 34, objectFit: "contain" }}
                  />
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
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !canFund}
                title={!canFund && fundDisabledReason !== null ? fundDisabledReason : undefined}
                onClick={() => onFundBuilding(b.id)}
              >
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain", marginRight: 3 }} />
                {uiText(lang, "Fund Work", "Góp vốn", "资助工程")}
              </button>
            </article>
          ))}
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
  readonly onProjectAction: (projectId: string, action: "pledge" | "fund" | "repair", amountLt: number) => void;
  readonly onToggleAccess: (projectId: string, open: boolean) => void;
}

/** Great Projects tab featuring painted stage illustrations, string-draft LT amount, Repair & exact site/owner/rank authority guards (`RC15-8C-P1-05`). */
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
  onToggleAccess,
}: ProvinceProjectsTabProps) {
  const [amountDraft, setAmountDraft] = useState<string>("100");
  const parsedAmt = Math.floor(Number(amountDraft));
  const effectiveAmt = Number.isFinite(parsedAmt) && parsedAmt >= 1 ? parsedAmt : 1;
  const cantAfford = playerBalanceLt !== null && playerBalanceLt + 1e-6 < effectiveAmt;

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-projects-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Great Projects", "Đại Công Trình", "大工程")}
        </strong>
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
            const isIntact = gp.standing_state.toLowerCase() === "intact";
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
            const contributeBlockedTip = !canContribute
              ? uiText(
                  lang,
                  "Travel to this project's site, own it, or belong to its founding sect to fund, pledge, or repair.",
                  "Hãy tới địa điểm công trình, làm chủ sở hữu hoặc thuộc tông môn sáng lập để góp vốn/tu sửa.",
                  "须身处工程所在地、为工程主人或隶属创建宗门方可资助、认捐或修缮。",
                )
              : cantAfford
                ? uiText(lang, "Insufficient Linh Thạch for this amount.", "Không đủ Linh Thạch cho số lượng này.", "灵石不足。")
                : undefined;
            const accessBlockedTip = !canManageAccess
              ? uiText(
                  lang,
                  "Only the project owner or an Elder/Vice Head/Supreme Elder/Sect Head of the governing or founding sect may toggle access.",
                  "Chỉ chủ sở hữu hoặc Trưởng Lão/Phó Tông Chủ/Thái Thượng/Tông Chủ tông môn quản lý mới được đổi quyền truy cập.",
                  "仅工程主人或管辖/创建宗门的长老、副宗主、太上长老、宗主可调整开放权限。",
                )
              : undefined;
            return (
              <article key={gp.id} style={PANEL_CARD_STYLE} data-testid={`province-gp-${gp.id}`}>
                <div
                  style={{
                    position: "relative",
                    height: 112,
                    borderRadius: 3,
                    overflow: "hidden",
                    border: "1.5px solid var(--ttd-brass-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                  }}
                >
                  <img
                    src={artUrl}
                    alt={`${gp.name} Stage ${gp.stage}`}
                    style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                  />
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      position: "absolute",
                      top: 6,
                      right: 6,
                      backgroundColor: "var(--ttd-lacquer-translucent)",
                      color: "var(--ttd-gold-text)",
                      borderColor: "var(--ttd-brass-bright)",
                    }}
                  >
                    {uiText(lang, `Stage ${gp.stage}`, `Giai đoạn ${gp.stage}`, `第${gp.stage}阶`)}
                  </span>
                </div>

                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8 }}>
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)" }}>
                    {gp.name}
                  </strong>
                  <span style={PILL_BADGE_STYLE}>{humanizeSlug(gp.standing_state)}</span>
                </div>

                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                  <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Treasury Pool", "Quỹ công trình", "工程池")}</span>
                  <strong style={{ color: "var(--ttd-ink-gilt)" }}>
                    {formatLt(gp.pool_lt)} / {formatLt(gp.target_cost_lt)} ({pct.toFixed(0)}%)
                  </strong>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                  <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-jade)" }} />
                </div>

                <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || !canContribute || cantAfford}
                    title={contributeBlockedTip}
                    onClick={() => {
                      setAmountDraft(String(effectiveAmt));
                      onProjectAction(gp.id, "fund", effectiveAmt);
                    }}
                  >
                    {uiText(lang, `Fund ${effectiveAmt} LT`, `Góp ${effectiveAmt} LT`, `资助 ${effectiveAmt} 灵石`)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy || !canContribute || cantAfford}
                    title={contributeBlockedTip}
                    onClick={() => {
                      setAmountDraft(String(effectiveAmt));
                      onProjectAction(gp.id, "pledge", effectiveAmt);
                    }}
                  >
                    {uiText(lang, `Pledge ${effectiveAmt} LT`, `Cam kết ${effectiveAmt} LT`, `认捐 ${effectiveAmt} 灵石`)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy || !canContribute || isIntact || cantAffordRepair}
                    title={
                      isIntact
                        ? uiText(lang, "Project is intact and does not need repair.", "Công trình còn nguyên vẹn.", "工程完好无损。")
                        : contributeBlockedTip
                    }
                    onClick={() => {
                      setAmountDraft(String(repairAmt));
                      onProjectAction(gp.id, "repair", repairAmt);
                    }}
                  >
                    {uiText(lang, `Repair ${repairAmt} LT`, `Tu sửa ${repairAmt} LT`, `修缮 ${repairAmt} 灵石`)}
                  </button>
                  {typeof gp.public_access === "boolean" ? (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || !canManageAccess}
                      title={accessBlockedTip}
                      data-testid={`btn-gp-access-${gp.id}`}
                      onClick={() => onToggleAccess(gp.id, !gp.public_access)}
                    >
                      {gp.public_access
                        ? uiText(lang, "Restrict Access", "Đóng cửa", "限制开放")
                        : uiText(lang, "Open Access", "Mở cửa", "开放访问")}
                    </button>
                  ) : (
                    <>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || !canManageAccess}
                        title={accessBlockedTip}
                        data-testid={`btn-gp-access-open-${gp.id}`}
                        onClick={() => onToggleAccess(gp.id, true)}
                      >
                        {uiText(lang, "Open Access", "Mở cửa", "开放访问")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || !canManageAccess}
                        title={accessBlockedTip}
                        data-testid={`btn-gp-access-restrict-${gp.id}`}
                        onClick={() => onToggleAccess(gp.id, false)}
                      >
                        {uiText(lang, "Restrict Access", "Đóng cửa", "限制开放")}
                      </button>
                    </>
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
