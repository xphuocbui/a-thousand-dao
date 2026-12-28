/**
 * v1 Tribulation Attempt Confirmation Body (`V19` TR-04..TR-06, Wave 25c parity):
 * - Crimson `HIGH-STAKES WARNING — HEAVENLY TRIBULATION` banner
 * - 2x2 Matte Parchment Grid:
 *   1. `PRE-FLIGHT LOADOUT CHECK (NO-HEAL RULE)` — itemized `suppressed_heal_sources` + sanctuary rest-pulse bonus
 *   2. `TRIBULATION OMEN CHECKLIST`
 *   3. `ATTEMPT & ODDS` — `PillRollChanceGauge` w/ breakdown tooltip, `Tĩnh Thất Pavilion`, `Hộ Pháp Protector`, post-fail Heart Demon/burn-life rows
 *   4. `YOUR SETUP (LOCKED ON CONFIRM)` — true `Starting Vitality` HP ratio (NEVER `100 - dan_doc`), Formation, Ground Tags, Slotted Arts, Prepared Talismans, Phù Bảo carry-over
 * - Optional `AscensionSanctuaryCard` for peak realm / sanctuary prep
 * - `TRIBULATION BOSS POOL` inset (strictly respects AC-TK-80 `bossRevealed` secrecy)
 */

import type { ReactNode } from "react";
import type { CharacterView, TalismanDetailView, TalismanItemDto, TribulationDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  formatLt,
  formatNum,
  formatRealm,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { SYM_FORMATION_ICON, artIconUrl } from "../fight/fight_dashboard_data.js";
import { TribulationAscensionCard } from "./TribulationAscensionCard.js";
import { TribulationBossPoolCard } from "./TribulationBossPoolCard.js";
import { TRIBULATION_BADGE_ICON } from "./tribulation_helpers.js";
import {
  collectSuppressedHealSources,
  computeTribulationOddsDetails,
  resolveStartingVitalityPct,
  type ExtendedTribulationDetailView,
  type SuppressedHealSource,
} from "./tribulation_logic.js";

export interface TribulationConfirmGridProps {
  readonly data: TribulationDetailView;
  readonly charData: CharacterView | null;
  readonly talismanDetail?: TalismanDetailView | null;
  readonly abodeGrade?: number;
  readonly abodeArrayLevel?: number;
  readonly useTalisman?: boolean;
  readonly burnLife?: boolean;
  readonly isPeakRealm?: boolean;
  readonly isHeavenlyTribulation: boolean;
  readonly bossRevealed: boolean;
  readonly bossPortraitUrl: string;
  readonly phase2Preview: boolean;
  readonly onTogglePhase2: () => void;
  readonly ownedDefTalismans: readonly TalismanItemDto[];
  readonly phaCanhCount: number;
  readonly prepControlsSlot: ReactNode;
  readonly lang: UiLang;
}

const CARD_HEADER_STYLE = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  color: "var(--ttd-ink-gilt)",
  textTransform: "uppercase" as const,
  letterSpacing: "0.04em",
};

function suppressedCategoryLabel(cat: SuppressedHealSource["category"], lang: UiLang): string {
  switch (cat) {
    case "pill": return uiText(lang, "Pill", "Đan", "丹药");
    case "stat": return uiText(lang, "Stat", "Chỉ số", "属性");
    case "trait": return uiText(lang, "Trait", "Đặc tính", "特性");
    case "gear": return uiText(lang, "Gear", "Trang bị", "法宝");
    case "abode": return uiText(lang, "Abode", "Động phủ", "洞府");
    default: return uiText(lang, "Art", "Pháp thuật", "术法");
  }
}

/** v1 Crimson High-Stakes Warning + 2x2 Confirmation Grid + Ascension Sanctuary + Boss Pool inset. */
export function TribulationConfirmGrid({
  data,
  charData,
  talismanDetail = null,
  abodeGrade = 0,
  abodeArrayLevel = 0,
  useTalisman = false,
  burnLife = false,
  isPeakRealm = false,
  isHeavenlyTribulation,
  bossRevealed,
  bossPortraitUrl,
  phase2Preview,
  onTogglePhase2,
  ownedDefTalismans,
  phaCanhCount,
  prepControlsSlot,
  lang,
}: TribulationConfirmGridProps) {
  const extData = data as ExtendedTribulationDetailView;
  const odds = computeTribulationOddsDetails(extData, charData, {
    useTalisman,
    burnLife,
    abodeGrade,
    abodeArrayLevel,
  });
  const displayOddsPct = burnLife && data.burn_life_available ? odds.burnLifeCombinedPct : odds.effectiveChancePct;
  const oddsToneBg =
    displayOddsPct >= 70
      ? "var(--ttd-odds-high-bg)"
      : displayOddsPct >= 45
        ? "var(--ttd-odds-mid-bg)"
        : "var(--ttd-odds-low-bg)";
  const oddsToneFg =
    displayOddsPct >= 70
      ? "var(--ttd-odds-high-fg)"
      : displayOddsPct >= 45
        ? "var(--ttd-odds-mid-fg)"
        : "var(--ttd-odds-low-fg)";

  // CRITICAL FIX: Read actual pre-breakthrough HP vitality ratio (NEVER `100 - charData.dan_doc`).
  const vitalityPct = resolveStartingVitalityPct(extData, charData);
  const suppressedSources = collectSuppressedHealSources(extData, charData);
  const baseRestPulses = typeof extData.base_rest_pulses === "number" ? extData.base_rest_pulses : isHeavenlyTribulation ? Math.max(1, data.strike_waves - 1) : 0;
  const bonusRestPulses = typeof extData.bonus_rest_pulses === "number" ? extData.bonus_rest_pulses : (abodeGrade >= 3 || abodeArrayLevel >= 2 ? 1 : 0);
  const totalRestPulses = typeof extData.rest_pulses === "number" ? extData.rest_pulses : baseRestPulses + bonusRestPulses;

  const formationName = charData?.formation?.diagram_name?.trim() || uiText(lang, "Plain Row", "Hàng Ngang", "平排阵");
  const groundTags: string[] = [...(extData.place_tags ?? [])];
  if (isHeavenlyTribulation && !groundTags.some((t) => t.toLowerCase() === "tribulation")) {
    groundTags.unshift("tribulation");
  }
  if (abodeArrayLevel > 0 && !groundTags.some((t) => t.toLowerCase() === "vein")) {
    groundTags.push("vein");
  }
  const slottedArts = charData?.plain_arts ?? [];
  const phuBaoItems = (talismanDetail?.talismans ?? []).filter((t) => t.is_phu_bao && !t.reserved && !t.consigned);
  const activePhuBao = phuBaoItems.find((t) => t.charges > 0) ?? phuBaoItems[0] ?? null;
  const phuBaoArmed = talismanDetail !== null ? !talismanDetail.phu_bao_safety_latch : false;

  const oddsBreakdownTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:tribulation:odds-breakdown",
    inlineFallback: buildInlineTooltip(
      "ui:tribulation:odds-breakdown",
      uiText(lang, "Breakthrough Odds Breakdown", "Chi Tiết Tỷ Lệ Đột Phá", "破境机率明细"),
      odds.breakdownLines.join("\n"),
      uiText(lang, `Effective: ${displayOddsPct.toFixed(1)}%`, `Hiệu lực: ${displayOddsPct.toFixed(1)}%`, `综合机率：${displayOddsPct.toFixed(1)}%`),
    ),
  });
  const phuBaoTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:tribulation:phu-bao-carryover",
    inlineFallback: buildInlineTooltip(
      "ui:tribulation:phu-bao-carryover",
      uiText(lang, "Tribulation Phù Bảo Carry-Over", "Phù Bảo Mang Theo Độ Kiếp", "渡劫符宝结余"),
      uiText(lang, "Phù Bảo charges carry across all strike waves in this tribulation. SAFE keeps the seal locked until armed.", "Lượt dùng Phù Bảo giữ nguyên qua mọi đợt lôi kiếp. Chế độ AN TOÀN khóa không tự kích hoạt.", "符宝充能将跨所有雷劫波次承继。安全锁开启时不会自动消耗。"),
    ),
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      {/* Crimson HIGH-STAKES WARNING banner (TR-04) */}
      <div
        role="alert"
        data-testid="tribulation-high-stakes-warning"
        style={{
          display: "flex",
          alignItems: "flex-start",
          gap: 10,
          padding: "10px 12px",
          borderRadius: 2,
          backgroundColor: "var(--ttd-crimson-lacquer)",
          border: "2px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-tab)",
        }}
      >
        <img src={TRIBULATION_BADGE_ICON} alt="" aria-hidden="true" width={24} height={24} style={{ flexShrink: 0, marginTop: 2 }} />
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", letterSpacing: "0.04em" }}>
            {isHeavenlyTribulation
              ? uiText(lang, "HIGH-STAKES WARNING — HEAVENLY TRIBULATION", "CẢNH BÁO SINH TỬ — THIÊN KIẾP ĐỘ PHÁ", "生死警示 — 渡劫破境")
              : uiText(lang, "HIGH-STAKES WARNING — REALM BREAKTHROUGH", "CẢNH BÁO — ĐỘT PHÁ ĐẠI CẢNH GIỚI", "警示 — 大境界突破")}
          </strong>
          <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
            {isHeavenlyTribulation
              ? uiText(
                  lang,
                  "Once confirmed, your loadout locks for the entire tribulation. HP carries across strike waves under the no-heal rule; failure inflicts severe Qi deviation or death.",
                  "Khi xác nhận, trang bị sẽ khóa suốt toàn bộ thiên kiếp. Sinh lực giữ nguyên qua các đợt sét (không hồi máu); thất bại sẽ tẩu hỏa nhập ma hoặc tử vong.",
                  "一旦确认，法宝与功法将于整个天劫期间锁定。各波雷劫间气血承继（禁疗规则），失败将导致严重走火入魔乃至陨落。",
                )
              : uiText(
                  lang,
                  "Once confirmed, breakthrough consumables are spent immediately. Failure causes Qi deviation and drains cultivation momentum.",
                  "Khi xác nhận, đan dược đột phá sẽ tiêu hao ngay lập tức. Thất bại sẽ gây tẩu hỏa nhập ma và hao tổn tu vi.",
                  "一旦确认，突破丹药将立即消耗。失败会导致走火入魔并损耗修为。",
                )}
          </p>
        </div>
      </div>

      {/* 2x2 Confirmation Grid (TR-05, W21-12-09: locked 2x2 symmetry, never 3+1) */}
      <div
        data-testid="tribulation-confirm-grid"
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
          gap: 10,
        }}
      >
        {/* Quadrant 1: PRE-FLIGHT LOADOUT CHECK (NO-HEAL RULE) */}
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={CARD_HEADER_STYLE}>
            <span>{uiText(lang, "PRE-FLIGHT LOADOUT CHECK (NO-HEAL RULE)", "KIỂM TRA HÀNH TRANG (KHÔNG HỒI MÁU)", "渡劫前查验（禁疗规则）")}</span>
            <span data-testid="tribulation-preflight-hp-pill" style={{ ...PILL_BADGE_STYLE, backgroundColor: oddsToneBg, color: oddsToneFg }}>
              {vitalityPct}% HP
            </span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", display: "flex", flexDirection: "column", gap: 6 }}>
            {suppressedSources.length > 0 ? (
              <div
                data-testid="tribulation-suppressed-heal-box"
                style={{
                  padding: "6px 8px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-cinnabar)",
                  backgroundColor: "var(--ttd-parchment-recess)",
                  display: "flex",
                  flexDirection: "column",
                  gap: 4,
                }}
              >
                <strong style={{ color: "var(--ttd-cinnabar)", fontSize: "var(--ttd-text-xs)" }}>
                  {uiText(
                    lang,
                    `${suppressedSources.length} suppressed healing source(s) detected under no-heal rule:`,
                    `Phát hiện ${suppressedSources.length} nguồn hồi máu bị vô hiệu hóa khi độ kiếp:`,
                    `检测到 ${suppressedSources.length} 项治疗来源在禁疗规则下失效：`,
                  )}
                </strong>
                {suppressedSources.map((src, idx) => {
                  const srcTip = createTooltipTriggerProps<HTMLDivElement>({
                    entityKey: `ui:tribulation:suppressed:${src.id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:tribulation:suppressed:${src.id}`,
                      src.label,
                      src.detail,
                      suppressedCategoryLabel(src.category, lang),
                    ),
                  });
                  return (
                    <div
                      key={src.id}
                      tabIndex={0}
                      data-testid={`tribulation-suppressed-source-${idx}`}
                      style={{ display: "flex", alignItems: "center", gap: 6, cursor: "help" }}
                      {...srcTip}
                    >
                      <span
                        style={{
                          ...PILL_BADGE_STYLE,
                          backgroundColor: "var(--ttd-crimson-lacquer)",
                          borderColor: "var(--ttd-brass-bright)",
                          color: "var(--ttd-gold-tab)",
                          fontSize: "var(--ttd-text-xs)",
                        }}
                      >
                        {suppressedCategoryLabel(src.category, lang)}
                      </span>
                      <span>{src.label}</span>
                    </div>
                  );
                })}
              </div>
            ) : (
              <div data-testid="tribulation-no-heal-clean" style={{ color: "var(--ttd-jade)", fontWeight: 600 }}>
                {uiText(
                  lang,
                  "✓ No wasted healing sources detected in current loadout.",
                  "✓ Không phát hiện nguồn hồi máu lãng phí trong đội hình hiện tại.",
                  "✓ 当前配置未检测到浪费的治疗来源。",
                )}
              </div>
            )}

            <div
              data-testid="tribulation-rest-pulse-note"
              style={{
                padding: "5px 7px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-base)",
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-muted)",
              }}
            >
              <div>
                {uiText(
                  lang,
                  "HP carries wave-to-wave without healing. Qi recovers between waves via rest pulses:",
                  "Sinh lực giữ nguyên giữa các đợt sét. Linh lực hồi phục giữa các đợt qua nhịp điều tức:",
                  "各波雷劫间气血承继不回血，灵力于波间通过休整恢复：",
                )}{" "}
                <strong style={{ color: "var(--ttd-ink-dark)" }}>
                  {totalRestPulses}
                  {bonusRestPulses > 0
                    ? ` (${baseRestPulses} + ${bonusRestPulses} ${uiText(lang, "Sanctuary", "Thánh Địa", "圣地")})`
                    : ""}
                </strong>
              </div>
            </div>

            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              <span style={PILL_BADGE_STYLE}>{uiText(lang, `Defense Talismans: ${ownedDefTalismans.length}`, `Phù Hộ Thân: ${ownedDefTalismans.length}`, `护身符：${ownedDefTalismans.length}`)}</span>
              <span style={PILL_BADGE_STYLE}>{uiText(lang, `Phá Cảnh Phù: ${phaCanhCount}`, `Phá Cảnh Phù: ${phaCanhCount}`, `破境符：${phaCanhCount}`)}</span>
            </div>
          </div>
        </section>

        {/* Quadrant 2: TRIBULATION OMEN CHECKLIST */}
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={CARD_HEADER_STYLE}>
            <span>{uiText(lang, "TRIBULATION OMEN CHECKLIST", "DẤU HIỆU THIÊN KIẾP", "天劫征兆清单")}</span>
            <span style={PILL_BADGE_STYLE}>
              {isHeavenlyTribulation
                ? uiText(lang, `${data.strike_waves} waves`, `${data.strike_waves} đợt`, `${data.strike_waves} 波`)
                : uiText(lang, "Breakthrough", "Đột phá", "突破")}
            </span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
          {data.prep_notes.length > 0 ? (
            <ul style={{ margin: 0, paddingLeft: 18, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", display: "flex", flexDirection: "column", gap: 3 }}>
              {data.prep_notes.map((note, idx) => (
                <li key={`note-${idx}`}>{note}</li>
              ))}
            </ul>
          ) : (
            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
              {uiText(
                lang,
                "No adverse omens flagged in current forecast. Maintain Dao Heart stability before entering the storm.",
                "Chưa ghi nhận hung triệu bất thường. Hãy giữ đạo tâm vững vàng trước khi bước vào lôi kiếp.",
                "当前卦象未见异兆，入阵前请稳固道心。",
              )}
            </div>
          )}
        </section>

        {/* Quadrant 3: ATTEMPT & ODDS */}
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}>
          <div style={CARD_HEADER_STYLE}>
            <span>{uiText(lang, "ATTEMPT & ODDS", "XÁC SUẤT & ĐAN DƯỢC", "破境机率与筹备")}</span>
            <span
              tabIndex={0}
              data-testid="tribulation-odds-badge"
              style={{ ...PILL_BADGE_STYLE, backgroundColor: oddsToneBg, color: oddsToneFg, fontWeight: 700, cursor: "help" }}
              {...oddsBreakdownTip}
            >
              {burnLife && data.burn_life_available
                ? `${formatNum(odds.effectiveChancePct, 1)}% → ${formatNum(odds.burnLifeCombinedPct, 1)}%`
                : `${formatNum(displayOddsPct, 1)}%`}
            </span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
            <div
              tabIndex={0}
              data-testid="tribulation-pill-roll-gauge"
              className="ttd-kit-bar-trough"
              style={{ height: 12, cursor: "help" }}
              {...oddsBreakdownTip}
            >
              <div style={{ height: "100%", width: `${Math.max(4, Math.min(100, displayOddsPct))}%`, backgroundColor: displayOddsPct >= 70 ? "var(--ttd-cult-bar-fill)" : displayOddsPct >= 45 ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)", borderRadius: 2 }} />
            </div>

          {/* Tĩnh Thất Pavilion / Hộ Pháp Protector / Post-Fail Heart Demon rows */}
          <div style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
            {odds.pavilionAvailable && (
              <div data-testid="tribulation-pavilion-row" style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
                <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Tĩnh Thất Pavilion", "Tĩnh Thất", "静室庇护")}</span>
                <strong style={{ color: odds.pavilionAffordable ? "var(--ttd-jade)" : "var(--ttd-cinnabar)" }}>
                  {odds.pavilionLabel}
                  {odds.pavilionFeeLt > 0 ? ` · ${formatLt(odds.pavilionFeeLt)}` : ""}
                  {odds.pavilionBacklashReducePct > 0 ? ` · −${odds.pavilionBacklashReducePct}% Tâm Ma` : ""}
                </strong>
              </div>
            )}
            <div data-testid="tribulation-protector-row" style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Hộ Pháp Protector", "Hộ Pháp", "护法守护")}</span>
              <strong style={{ color: odds.protectorName !== null ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
                {odds.protectorName !== null
                  ? `${odds.protectorName} (−${odds.protectorTuViSavePct}% Tu Vi · −${odds.protectorTamMaSavePct}% Tâm Ma · 0% odds Δ)`
                  : uiText(lang, "None assigned", "Chưa có Hộ Pháp", "暂无护法")}
              </strong>
            </div>
            <div data-testid="tribulation-post-fail-row" style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Post-Fail Backlash", "Phản Phệ Khi Thất Bại", "失败反噬")}</span>
              <strong style={{ color: "var(--ttd-cinnabar)" }}>
                {odds.backlashAfterFailPct}% ({uiText(lang, "Heart Demon", "Tâm Ma", "心魔")} +{odds.projectedFailTamMaGain} → {odds.projectedFailTamMa})
              </strong>
            </div>
          </div>

          {prepControlsSlot}
        </section>

        {/* Quadrant 4: YOUR SETUP (LOCKED ON CONFIRM) */}
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={CARD_HEADER_STYLE}>
            <span>{uiText(lang, "YOUR SETUP (LOCKED ON CONFIRM)", "TRẠNG THÁI (KHÓA KHI XÁC NHẬN)", "当前备战（确认后锁定）")}</span>
            <span style={PILL_BADGE_STYLE}>{formatRealm(data.current_realm_index, lang)}</span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
          <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "Starting Vitality", "Sinh lực khởi đầu", "初始气血")}
              </span>
              <strong data-testid="tribulation-starting-vitality-val">{vitalityPct}%</strong>
            </div>
            <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
              <div style={{ height: "100%", width: `${vitalityPct}%`, backgroundColor: vitalityPct >= 80 ? "var(--ttd-cult-bar-fill)" : vitalityPct >= 50 ? "var(--ttd-brass-bright)" : "var(--ttd-cinnabar)", borderRadius: 2 }} />
            </div>

            <div data-testid="tribulation-setup-formation" style={{ display: "flex", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Formation", "Trận pháp", "阵法")}</span>
              <strong>{formationName}</strong>
            </div>

            <div data-testid="tribulation-setup-ground-tags" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Ground Tags", "Địa thế", "地脉标签")}</span>
              <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
                {groundTags.length > 0 ? (
                  groundTags.map((tg) => (
                    <span key={tg} style={PILL_BADGE_STYLE}>
                      {tg}
                    </span>
                  ))
                ) : (
                  <span style={{ color: "var(--ttd-ink-muted)" }}>—</span>
                )}
              </div>
            </div>

            <div data-testid="tribulation-setup-slotted-arts" style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)" }}>
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, `Slotted Arts (${slottedArts.length})`, `Pháp Thuật Gắn Sẵn (${slottedArts.length})`, `已装配术法（${slottedArts.length}）`)}
              </span>
              <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
                {slottedArts.length > 0 ? (
                  slottedArts.map((art) => (
                    <span key={art.art_id} style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                      <img
                        src={artIconUrl(art.art_id)}
                        alt=""
                        aria-hidden="true"
                        width={14}
                        height={14}
                        style={{ borderRadius: 2, objectFit: "cover" }}
                        onError={(ev) => { ev.currentTarget.src = SYM_FORMATION_ICON; }}
                      />
                      <span>{art.name}</span>
                    </span>
                  ))
                ) : (
                  <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                    {uiText(lang, "None slotted.", "Chưa gắn pháp thuật.", "未装配术法。")}
                  </span>
                )}
              </div>
            </div>

            <div style={{ display: "flex", gap: 5, flexWrap: "wrap", marginTop: 2 }}>
              {ownedDefTalismans.length > 0 ? (
                ownedDefTalismans.slice(0, 6).map((t) => (
                  <span key={t.item_id} style={PILL_BADGE_STYLE}>
                    {t.name} ({t.charges})
                  </span>
                ))
              ) : (
                <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic", fontSize: "var(--ttd-text-xs)" }}>
                  {uiText(lang, "No prepared defense talismans.", "Chưa có phù hộ thân nào.", "未备护身符箓。")}
                </span>
              )}
            </div>

            <div
              tabIndex={0}
              data-testid="tribulation-setup-phu-bao"
              style={{ display: "flex", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)", cursor: "help" }}
              {...phuBaoTip}
            >
              <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Phù Bảo Carry-Over", "Phù Bảo Mang Theo", "符宝承继")}</span>
              <strong style={{ color: activePhuBao !== null && phuBaoArmed ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                {activePhuBao !== null
                  ? `${activePhuBao.charges}/${Math.max(1, activePhuBao.max_charges)} · ${phuBaoArmed ? uiText(lang, "ARMED", "SẴN SÀNG", "已解锁") : uiText(lang, "SAFE", "AN TOÀN", "安全锁")}`
                  : uiText(lang, "None slotted", "Không có", "未装配")}
              </strong>
            </div>
          </div>
        </section>
      </div>

      {/* Ascension Sanctuary Card (peak realm or sanctuary-eligible) */}
      {(isPeakRealm || abodeGrade >= 2 || typeof extData.sanctuary_prep_mult === "number") && (
        <TribulationAscensionCard
          data={extData}
          abodeGrade={abodeGrade}
          abodeArrayLevel={abodeArrayLevel}
          playerBalanceLt={charData?.balance_lt ?? 0}
          lang={lang}
        />
      )}

      {/* TRIBULATION BOSS POOL inset (TR-06 — respects AC-TK-80 boss secrecy) */}
      <TribulationBossPoolCard
        data={data}
        isHeavenlyTribulation={isHeavenlyTribulation}
        bossRevealed={bossRevealed}
        bossPortraitUrl={bossPortraitUrl}
        phase2Preview={phase2Preview}
        onTogglePhase2={onTogglePhase2}
        lang={lang}
      />
    </div>
  );
}
