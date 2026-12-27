/**
 * v1 Tribulation Attempt Confirmation Body (`V19` TR-04, TR-05, TR-06):
 * - Crimson `HIGH-STAKES WARNING — HEAVENLY TRIBULATION` banner
 * - 2x2 Matte Parchment Grid:
 *   1. `PRE-FLIGHT LOADOUT CHECK (NO-HEAL RULE)`
 *   2. `TRIBULATION OMEN CHECKLIST`
 *   3. `ATTEMPT & ODDS` (`PillRollChanceGauge` + prep controls)
 *   4. `YOUR SETUP (LOCKED ON CONFIRM)` (`StartingVitalityGauge` + defense talismans)
 * - `TRIBULATION BOSS POOL` inset (strictly respects AC-TK-80 `bossRevealed` secrecy)
 */

import type { ReactNode } from "react";
import type { CharacterView, TalismanItemDto, TribulationDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  formatNum,
  formatRealm,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { TRIBULATION_BADGE_ICON } from "./tribulation_helpers.js";

export interface TribulationConfirmGridProps {
  readonly data: TribulationDetailView;
  readonly charData: CharacterView | null;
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

/** v1 Crimson High-Stakes Warning + 2x2 Confirmation Grid + Boss Pool inset. */
export function TribulationConfirmGrid({
  data,
  charData,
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
  const survivalPct = Math.round(data.survival_estimate * 100);
  const oddsToneBg =
    survivalPct >= 70
      ? "var(--ttd-odds-high-bg)"
      : survivalPct >= 45
        ? "var(--ttd-odds-mid-bg)"
        : "var(--ttd-odds-low-bg)";
  const oddsToneFg =
    survivalPct >= 70
      ? "var(--ttd-odds-high-fg)"
      : survivalPct >= 45
        ? "var(--ttd-odds-mid-fg)"
        : "var(--ttd-odds-low-fg)";

  const vitalityPct =
    charData !== null
      ? Math.max(10, Math.min(100, Math.round(100 - Math.max(0, charData.dan_doc))))
      : 100;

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
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: oddsToneBg, color: oddsToneFg }}>
              {vitalityPct}% HP
            </span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", display: "flex", flexDirection: "column", gap: 4 }}>
            <div>
              {uiText(
                lang,
                "HP carries directly from wave to wave — bring defense talismans and reliable damage mitigation before confirming.",
                "Sinh lực giữ nguyên giữa các đợt sét — hãy mang theo phù hộ thân và công pháp phòng ngự trước khi xác nhận.",
                "各波天雷间气血直接承继——请备齐护身符箓与减伤功法后再行启阵。",
              )}
            </div>
            <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
              <span style={PILL_BADGE_STYLE}>
                {uiText(
                  lang,
                  `Defense Talismans: ${ownedDefTalismans.length}`,
                  `Phù Hộ Thân: ${ownedDefTalismans.length}`,
                  `护身符：${ownedDefTalismans.length}`,
                )}
              </span>
              <span style={PILL_BADGE_STYLE}>
                {uiText(lang, `Phá Cảnh Phù: ${phaCanhCount}`, `Phá Cảnh Phù: ${phaCanhCount}`, `破境符：${phaCanhCount}`)}
              </span>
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
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}>
          <div style={CARD_HEADER_STYLE}>
            <span>{uiText(lang, "ATTEMPT & ODDS", "XÁC SUẤT & ĐAN DƯỢC", "破境机率与筹备")}</span>
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: oddsToneBg, color: oddsToneFg, fontWeight: 700 }}>
              {formatNum(survivalPct, 0)}%
            </span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
          <div className="ttd-kit-bar-trough" style={{ height: 12 }}>
            <div
              style={{
                height: "100%",
                width: `${Math.max(4, Math.min(100, survivalPct))}%`,
                backgroundColor:
                  survivalPct >= 70
                    ? "var(--ttd-cult-bar-fill)"
                    : survivalPct >= 45
                      ? "var(--ttd-brass-bright)"
                      : "var(--ttd-cinnabar)",
                borderRadius: 2,
              }}
            />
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
              <strong>{vitalityPct}%</strong>
            </div>
            <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
              <div
                style={{
                  height: "100%",
                  width: `${vitalityPct}%`,
                  backgroundColor: "var(--ttd-cult-bar-fill)",
                  borderRadius: 2,
                }}
              />
            </div>
            <div style={{ display: "flex", gap: 5, flexWrap: "wrap", marginTop: 2 }}>
              {ownedDefTalismans.length > 0 ? (
                ownedDefTalismans.slice(0, 6).map((t) => (
                  <span key={t.item_id} style={PILL_BADGE_STYLE}>
                    {t.name} ({t.charges})
                  </span>
                ))
              ) : (
                <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                  {uiText(lang, "No prepared defense talismans.", "Chưa có phù hộ thân nào.", "未备护身符箓。")}
                </span>
              )}
            </div>
          </div>
        </section>
      </div>

      {/* TRIBULATION BOSS POOL inset (TR-06 — respects AC-TK-80 boss secrecy) */}
      <section
        data-testid="tribulation-boss-pool"
        tabIndex={0}
        className="ttd-v1-inset"
        style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}
        {...createTooltipTriggerProps<HTMLElement>({
          entityKey: `ui:tribulation:boss:${data.boss_id || "sealed"}`,
          inlineFallback: buildInlineTooltip(
            `ui:tribulation:boss:${data.boss_id || "sealed"}`,
            isHeavenlyTribulation ? data.boss_name : uiText(lang, "Major Realm Breakthrough", "Đột Phá Đại Cảnh Giới", "大境界突破"),
            bossRevealed
              ? uiText(lang, "Manifested guardian for this tribulation cycle.", "Thủ lĩnh thiên kiếp đã hiển lộ trong kỳ này.", "此劫镇守灵尊已然显形。")
              : uiText(lang, "Guardian identity stays sealed until attempt confirmation.", "Thủ lĩnh thiên kiếp được phong ấn tới khi xác nhận.", "具体灵尊于启阵前方才揭晓。"),
          ),
        })}
      >
        <div style={CARD_HEADER_STYLE}>
          <span>{uiText(lang, "TRIBULATION BOSS POOL", "THIÊN KIẾP THỦ LĨNH", "天劫镇守灵尊")}</span>
          <span style={PILL_BADGE_STYLE}>
            {bossRevealed
              ? uiText(lang, "Manifested", "Đã Hiện Hình", "已显形")
              : uiText(lang, "Draw Sealed Until Confirm", "Ẩn Cho Tới Khi Xác Nhận", "启阵前方显真身")}
          </span>
        </div>
        <hr style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
          <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 4 }}>
            <div
              style={{
                width: 68,
                height: 68,
                borderRadius: 3,
                overflow: "hidden",
                border: "2px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-header)",
              }}
            >
              <img
                src={bossPortraitUrl}
                alt={data.boss_name}
                style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
              />
            </div>
            {bossRevealed && (
              <button
                type="button"
                className="ttd-wood-btn"
                style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
                onClick={onTogglePhase2}
              >
                {phase2Preview
                  ? uiText(lang, "Phase 1 Form", "Hình Thái 1", "一阶形态")
                  : uiText(lang, "Phase 2 Wrath", "Hình Thái 2", "二阶狂怒")}
              </button>
            )}
          </div>
          <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 3 }}>
            <strong
              data-testid="tribulation-boss-name"
              style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-link)" }}
            >
              {isHeavenlyTribulation
                ? data.boss_name
                : uiText(lang, "Major Realm Breakthrough (no heavenly boss)", "Đột phá đại cảnh giới (không có thiên kiếp)", "大境界突破（无天劫boss）")}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
              {bossRevealed
                ? uiText(
                    lang,
                    "Guardian spirit manifested for this tribulation cycle. Survive all strike waves to claim heavenly rewards.",
                    "Lôi kiếp thủ lĩnh đã hiển lộ trong kỳ này. Vượt qua tất cả các đợt sét để lĩnh thưởng thiên địa.",
                    "此劫镇守灵尊已然显形，撑过全部雷劫波次即可领取天地赐福。",
                  )
                : uiText(
                    lang,
                    "The exact guardian draw stays sealed until you confirm the attempt — prepare balanced elemental defenses.",
                    "Thủ lĩnh thiên kiếp được phong ấn cho tới khi xác nhận độ kiếp — hãy chuẩn bị phòng ngự ngũ hành cân bằng.",
                    "具体天劫灵尊于启阵前方才揭晓，请均衡备战五行防御。",
                  )}
            </span>
          </div>
        </div>
      </section>
    </div>
  );
}
