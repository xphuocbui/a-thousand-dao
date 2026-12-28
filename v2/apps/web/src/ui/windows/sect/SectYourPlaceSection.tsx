/**
 * "Your Place" rank ladder, yearly stipend readout + tooltip, next-rank promotion
 * gate checklist (`seal_jade` / `badge_lock_brass`), Cancel-first promote confirm,
 * and Enforcement Hall discipline/expulsion atonement panel (`sect_window.gd:960-1122, 2961-3057`).
 */

import { useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  formatLt,
  formatNum,
  formatRealm,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  canonicalSectLadderRank,
  formatSectRank,
  trSect,
} from "./sect_helpers.js";

const SECT_LADDER_RANKS = ["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"] as const;

const STIPEND_BASE_BY_REALM = [24, 72, 216, 648, 1944] as const;
const STIPEND_RANK_MULT: Readonly<Record<string, number>> = {
  ngoai_mon: 1.0,
  noi_mon: 1.5,
  truong_lao: 2.5,
  tong_chu: 4.0,
};

const ATONEMENT_REALM_MULT = [1.0, 2.0, 4.0, 8.0, 16.0] as const;

export interface PromotionGateSpec {
  readonly nextRank: string | null;
  readonly reachable: boolean;
  readonly contribCost: number;
  readonly reqRealm: number;
  readonly reqStanding: number;
  readonly gates: ReadonlyArray<{
    readonly key: "realm" | "contribution" | "standing";
    readonly met: boolean;
    readonly haveText: string;
    readonly needText: string;
  }>;
  readonly allMet: boolean;
}

/** Evaluates next-rank promotion gate checklist from `assets/data/sects_members.json` (`F13`). */
export function evaluatePromotionChecklist(params: {
  readonly currentRank: string | null;
  readonly currentRankId?: string | null;
  readonly realmIndex: number;
  readonly contribution: number;
  readonly standing: number;
  readonly lang: UiLang;
}): PromotionGateSpec {
  const canon = canonicalSectLadderRank(params.currentRank, params.currentRankId) || "ngoai_mon";
  if (canon === "tong_chu") {
    return { nextRank: null, reachable: false, contribCost: 0, reqRealm: 0, reqStanding: 0, gates: [], allMet: false };
  }
  if (canon === "truong_lao") {
    return {
      nextRank: "tong_chu",
      reachable: false,
      contribCost: 1500,
      reqRealm: 3,
      reqStanding: 60,
      gates: [
        { key: "realm", met: params.realmIndex >= 3, haveText: formatRealm(params.realmIndex, params.lang), needText: formatRealm(3, params.lang) },
        { key: "contribution", met: params.contribution >= 1500, haveText: formatNum(params.contribution, 0), needText: "1,500" },
        { key: "standing", met: params.standing >= 60, haveText: formatNum(params.standing, 0), needText: "60" },
      ],
      allMet: false,
    };
  }
  const target = canon === "noi_mon"
    ? { nextRank: "truong_lao", reqRealm: 2, contribCost: 3000, reqStanding: 40 }
    : { nextRank: "noi_mon", reqRealm: 1, contribCost: 400, reqStanding: 0 };
  const gates = [
    { key: "realm" as const, met: params.realmIndex >= target.reqRealm, haveText: formatRealm(params.realmIndex, params.lang), needText: formatRealm(target.reqRealm, params.lang) },
    { key: "contribution" as const, met: params.contribution >= target.contribCost, haveText: formatNum(params.contribution, 0), needText: formatNum(target.contribCost, 0) },
    { key: "standing" as const, met: params.standing >= target.reqStanding, haveText: formatNum(params.standing, 0), needText: formatNum(target.reqStanding, 0) },
  ];
  return {
    nextRank: target.nextRank,
    reachable: true,
    contribCost: target.contribCost,
    reqRealm: target.reqRealm,
    reqStanding: target.reqStanding,
    gates,
    allMet: gates.every((g) => g.met),
  };
}

/** Computes yearly stipend Spirit Stones & contribution multiplier matching `economy.json` & `sects_members.json`. */
export function computeYearlyStipend(realmIndex: number, rank: string | null, rankId?: string | null): {
  readonly yearlyLt: number;
  readonly yearlyCp: number;
  readonly rankMult: number;
} {
  const canon = canonicalSectLadderRank(rank, rankId) || "ngoai_mon";
  const mult = STIPEND_RANK_MULT[canon] ?? 1.0;
  const rIdx = Math.max(0, Math.min(STIPEND_BASE_BY_REALM.length - 1, Math.trunc(realmIndex)));
  const yearlyLt = Math.round((STIPEND_BASE_BY_REALM[rIdx] ?? 24) * mult);
  const yearlyCp = Math.round(15 * mult);
  return { yearlyLt, yearlyCp, rankMult: mult };
}

export interface SectYourPlaceSectionProps {
  readonly isMember: boolean;
  readonly playerRank: string | null;
  readonly playerRankId: string | null;
  readonly playerRealmIndex: number;
  readonly playerContribution: number;
  readonly playerStanding: number;
  readonly playerExpelled: boolean;
  readonly atSectSeat: boolean;
  readonly yearlyStipendLt?: number;
  readonly yearlyStipendCp?: number;
  readonly enforcementWarning?: string | null;
  readonly enforcementWarningCount?: number;
  readonly atonementCooldownLeft?: number;
  readonly atonementStoneCost?: number;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onPromoteSelf: () => void;
  readonly onAtoneExpulsion: () => void;
}

/** Renders "Your Place" full rank ladder, stipend, promotion gate checklist, Cancel-first confirm, and Enforcement Hall. */
export function SectYourPlaceSection({
  isMember,
  playerRank,
  playerRankId,
  playerRealmIndex,
  playerContribution,
  playerStanding,
  playerExpelled,
  atSectSeat,
  yearlyStipendLt,
  yearlyStipendCp,
  enforcementWarning = null,
  enforcementWarningCount = 0,
  atonementCooldownLeft = 0,
  atonementStoneCost,
  disabledAll,
  lang,
  onPromoteSelf,
  onAtoneExpulsion,
}: SectYourPlaceSectionProps) {
  const [confirmPromote, setConfirmPromote] = useState(false);
  const [confirmAtone, setConfirmAtone] = useState(false);
  const canonRank = canonicalSectLadderRank(playerRank, playerRankId) || "ngoai_mon";
  const checklist = evaluatePromotionChecklist({
    currentRank: playerRank,
    currentRankId: playerRankId,
    realmIndex: playerRealmIndex,
    contribution: playerContribution,
    standing: playerStanding,
    lang,
  });
  const baseStipend = computeYearlyStipend(playerRealmIndex, playerRank, playerRankId);
  const stipend = {
    yearlyLt: typeof yearlyStipendLt === "number" && Number.isFinite(yearlyStipendLt) && yearlyStipendLt > 0 ? yearlyStipendLt : baseStipend.yearlyLt,
    yearlyCp: typeof yearlyStipendCp === "number" && Number.isFinite(yearlyStipendCp) && yearlyStipendCp > 0 ? yearlyStipendCp : baseStipend.yearlyCp,
    rankMult: baseStipend.rankMult,
  };
  const stipendTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:sect:yearly_stipend",
    inlineFallback: buildInlineTooltip(
      "ui:sect:yearly_stipend",
      trSect(lang, "Yearly Sect Stipend", "Bổng Lộc Hằng Năm", "宗门岁俸"),
      trSect(
        lang,
        `Rank multiplier ×${stipend.rankMult.toFixed(2)} paid across 4 seasons (${formatLt(stipend.yearlyLt, lang)} + ${stipend.yearlyCp} contribution / year).`,
        `Hệ số chức vị ×${stipend.rankMult.toFixed(2)} chi trả qua 4 mùa (${formatLt(stipend.yearlyLt, lang)} + ${stipend.yearlyCp} cống hiến / năm).`,
        `职阶倍率 ×${stipend.rankMult.toFixed(2)}，按四季发放（年俸 ${formatLt(stipend.yearlyLt, lang)} + ${stipend.yearlyCp} 贡献）。`,
      ),
    ),
  });

  const hasWarning = !playerExpelled && ((enforcementWarning !== null && enforcementWarning.trim().length > 0) || (playerStanding < -25 && playerStanding > -30));
  const isHostile = !playerExpelled && playerStanding <= -30;
  const showEnforcement = playerExpelled || hasWarning || isHostile;
  const atoneCostLt = typeof atonementStoneCost === "number" && Number.isFinite(atonementStoneCost) && atonementStoneCost > 0
    ? Math.round(atonementStoneCost)
    : Math.round(500 * (ATONEMENT_REALM_MULT[Math.max(0, Math.min(4, Math.trunc(playerRealmIndex)))] ?? 1));
  const atoneCooldownBlocked = atonementCooldownLeft > 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      {isMember && (
        <section style={{ ...PANEL_CARD_STYLE, gap: 6 }} data-testid="sect-your-place-section">
          <div style={{ display: "flex", alignItems: "center", gap: 6, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {trSect(lang, "YOUR PLACE IN THE SECT", "ĐỊA VỊ TRONG TÔNG MÔN", "宗门位阶")}
            </strong>
          </div>

          {/* Full Rank Ladder with CurrentRankPill */}
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }} data-testid="sect-rank-ladder">
            <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
              {trSect(lang, "Ladder:", "Thang bậc:", "阶梯：")}
            </span>
            {SECT_LADDER_RANKS.map((rk, idx) => {
              const isCurrent = rk === canonRank;
              return (
                <span key={rk} style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                  {idx > 0 && <span style={{ color: "var(--ttd-ink-muted)" }}>·</span>}
                  {isCurrent ? (
                    <span
                      data-testid="sect-current-rank-pill"
                      style={{
                        display: "inline-flex",
                        alignItems: "center",
                        gap: 4,
                        padding: "1px 7px",
                        borderRadius: 3,
                        border: "1px solid var(--ttd-brass-bright)",
                        backgroundColor: "var(--ttd-row-paper-sel)",
                        fontWeight: 700,
                        color: "var(--ttd-ink-dark)",
                      }}
                    >
                      <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                      {formatSectRank(rk, lang)}
                    </span>
                  ) : (
                    <span style={{ color: "var(--ttd-ink-muted)" }}>{formatSectRank(rk, lang)}</span>
                  )}
                </span>
              );
            })}
          </div>

          {/* Yearly Stipend Row with Hover Tooltip */}
          <div
            {...stipendTip}
            data-testid="sect-yearly-stipend-row"
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 6,
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-ink-dark)",
              cursor: "help",
              padding: "3px 6px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-parchment-well)",
              border: "1px solid var(--ttd-parchment-border)",
              alignSelf: "flex-start",
            }}
          >
            <strong>{trSect(lang, "Yearly Stipend:", "Bổng lộc năm:", "岁俸：")}</strong>
            <SpiritStoneAmount amount={stipend.yearlyLt} size={13} />
            <span>· +{stipend.yearlyCp} {trSect(lang, "contrib", "cống hiến", "贡献")}</span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>(×{stipend.rankMult.toFixed(2)})</span>
          </div>

          {/* Next-Rank Promotion Gate Checklist */}
          {checklist.nextRank === null ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", fontWeight: 600 }}>
              {trSect(lang, "You hold the highest rank in this sect.", "Bạn đang giữ vị trí cao nhất trong tông môn.", "你已位居本宗最高之位。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="sect-promotion-checklist">
              <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                {trSect(lang, `Next Rank: ${formatSectRank(checklist.nextRank, lang)}`, `Bậc kế tiếp: ${formatSectRank(checklist.nextRank, lang)}`, `下一阶：${formatSectRank(checklist.nextRank, lang)}`)}
                {!checklist.reachable && ` (${trSect(lang, "Claim or Challenge Head in Diplomacy", "Nhận vị hoặc Khiêu chiến tại Ngoại giao", "请于外交页请立或挑战宗主")})`}
              </div>
              {checklist.gates.map((g) => (
                <div key={g.key} data-testid={`sect-gate-row-${g.key}`} style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                  <img
                    src={g.met ? "/assets/ui/ornaments/seal_jade.png" : "/assets/icons/ui/badge_lock_brass.png"}
                    alt={g.met ? "met" : "locked"}
                    width={14}
                    height={14}
                    style={{ objectFit: "contain", flexShrink: 0 }}
                  />
                  <span style={{ color: g.met ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)", fontWeight: 600 }}>
                    {g.key === "realm"
                      ? trSect(lang, "Realm", "Cảnh giới", "境界")
                      : g.key === "contribution"
                        ? trSect(lang, "Contribution", "Cống hiến", "贡献")
                        : trSect(lang, "Standing", "Uy tín", "声望")}: {g.haveText} / {g.needText}
                  </span>
                </div>
              ))}

              {checklist.reachable && (
                confirmPromote ? (
                  <div
                    role="alertdialog"
                    data-testid="sect-promote-confirm-row"
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      flexWrap: "wrap",
                      gap: 6,
                      padding: "6px 8px",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-brass-bright)",
                      backgroundColor: "var(--ttd-row-paper-sel)",
                      fontSize: "var(--ttd-text-xs)",
                    }}
                  >
                    <span>
                      {trSect(
                        lang,
                        `Promote to ${formatSectRank(checklist.nextRank, lang)}? Spends ${formatNum(checklist.contribCost, 0)} contribution.`,
                        `Thăng lên ${formatSectRank(checklist.nextRank, lang)}? Tốn ${formatNum(checklist.contribCost, 0)} cống hiến.`,
                        `晋升为${formatSectRank(checklist.nextRank, lang)}？将消耗 ${formatNum(checklist.contribCost, 0)} 贡献。`,
                      )}
                    </span>
                    <div style={{ display: "flex", gap: 5 }}>
                      <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-sect-promote-cancel" onClick={() => setConfirmPromote(false)}>
                        {trSect(lang, "Cancel", "Hủy", "取消")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={disabledAll}
                        data-testid="btn-sect-promote-confirm"
                        onClick={() => {
                          setConfirmPromote(false);
                          onPromoteSelf();
                        }}
                      >
                        {trSect(lang, "Confirm Promote", "Xác nhận thăng cấp", "确认晋升")}
                      </button>
                    </div>
                  </div>
                ) : (
                  <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 2 }}>
                    <button
                      type="button"
                      className={checklist.allMet ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
                      disabled={disabledAll || !checklist.allMet}
                      data-testid="btn-sect-place-promote"
                      onClick={() => setConfirmPromote(true)}
                    >
                      {trSect(lang, `Promote (${formatNum(checklist.contribCost, 0)} contrib)`, `Thăng cấp (${formatNum(checklist.contribCost, 0)} cống hiến)`, `晋升 (${formatNum(checklist.contribCost, 0)} 贡献)`)}
                    </button>
                  </div>
                )
              )}
            </div>
          )}
        </section>
      )}

      {/* Enforcement Hall Panel (`sect_window.gd:2961-3057`) */}
      {showEnforcement && (
        <section
          data-testid="sect-enforcement-hall"
          style={{
            ...PANEL_CARD_STYLE,
            borderColor: "var(--ttd-cinnabar-light)",
            backgroundColor: "var(--ttd-delta-bad-bg)",
            gap: 5,
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/status_warn.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-neg)" }}>
              {trSect(lang, "ENFORCEMENT HALL (CHẤP PHÁP ĐƯỜNG)", "CHẤP PHÁP ĐƯỜNG", "执法堂")}
            </strong>
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
            {playerExpelled
              ? trSect(
                  lang,
                  `Expelled from this sect. Atonement resets standing to -20 after an 8-season cooldown (base cost ${formatLt(atoneCostLt, lang)}).`,
                  `Đã bị trục xuất khỏi tông môn. Chuộc tội hồi tông cần qua 8 mùa chờ (phí chuẩn ${formatLt(atoneCostLt, lang)}).`,
                  `已被逐出宗门。须满 8 季冷却后方可缴纳 ${formatLt(atoneCostLt, lang)} 赎罪归宗。`,
                )
              : isHostile
                ? trSect(
                    lang,
                    `Hostile standing (${formatNum(playerStanding, 0)} ≤ -30): sect halls and treasury access are suspended until standing recovers.`,
                    `Uy tín thù địch (${formatNum(playerStanding, 0)} ≤ -30): tạm khóa Bảo Khố và Tàng Kinh Các cho tới khi khôi phục uy tín.`,
                    `声望敌对（${formatNum(playerStanding, 0)} ≤ -30）：宝库与藏经阁权限已暂停，直至声望恢复。`,
                  )
                : trSect(
                    lang,
                    `Disciplinary warning (${formatNum(playerStanding, 0)} ≤ -25): further offenses risk formal expulsion at -50 standing.`,
                    `Cảnh cáo kỷ luật (${formatNum(playerStanding, 0)} ≤ -25): tái phạm dưới -50 uy tín sẽ bị trục xuất.`,
                    `执法堂警告（${formatNum(playerStanding, 0)} ≤ -25）：若声望跌至 -50 以下将被逐出师门。`,
                  )}
          </div>
          {playerExpelled && (
            confirmAtone ? (
              <div role="alertdialog" data-testid="sect-atone-confirm-row" style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}>
                <span>{trSect(lang, `Pay ${formatLt(atoneCostLt, lang)} to atone?`, `Trả ${formatLt(atoneCostLt, lang)} để chuộc tội?`, `支付 ${formatLt(atoneCostLt, lang)} 赎罪？`)}</span>
                <button type="button" className="ttd-wood-btn" autoFocus onClick={() => setConfirmAtone(false)}>{trSect(lang, "Cancel", "Hủy", "取消")}</button>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabledAll || !atSectSeat || atoneCooldownBlocked} data-testid="btn-sect-enforcement-atone-confirm" onClick={() => { setConfirmAtone(false); onAtoneExpulsion(); }}>
                  {trSect(lang, "Confirm", "Xác nhận", "确认")}
                </button>
              </div>
            ) : (
              <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={disabledAll || !atSectSeat || atoneCooldownBlocked}
                  data-testid="btn-sect-enforcement-atone"
                  onClick={() => setConfirmAtone(true)}
                >
                  {trSect(lang, `Atone Expulsion (${formatLt(atoneCostLt, lang)})`, `Chuộc tội (${formatLt(atoneCostLt, lang)})`, `赎罪 (${formatLt(atoneCostLt, lang)})`)}
                </button>
                {atoneCooldownBlocked && (
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {trSect(lang, `Cooldown: ${atonementCooldownLeft} seasons`, `Chờ: ${atonementCooldownLeft} mùa`, `冷却：${atonementCooldownLeft} 季`)}
                  </span>
                )}
              </div>
            )
          )}
          {!playerExpelled && enforcementWarningCount > 0 && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
              {trSect(lang, `Warnings recorded: ${enforcementWarningCount}`, `Số lần cảnh cáo: ${enforcementWarningCount}`, `已记录警告：${enforcementWarningCount} 次`)}
            </div>
          )}
        </section>
      )}
    </div>
  );
}
