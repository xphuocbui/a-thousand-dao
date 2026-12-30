/**
 * Extracted modal header chrome & auxiliary payload sections for `EventDialogueModal.tsx`
 * keeping `EventDialogueModal.tsx` well under the 550 LOC ceiling.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 * Strictly zero raw color literals, zero untyped casts, zero native HTML `title=`.
 */

import type { CSSProperties } from "react";
import type { PendingModalPayload } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../components/index.js";
import type { SeasonSummaryPayload } from "./event_modal_helpers.js";

export const EVENT_BODY_WELL_STYLE: CSSProperties = {
  minHeight: 100,
  maxHeight: 360,
  overflowY: "auto",
  padding: "11px 13px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-light)",
  fontSize: "var(--ttd-text-small)",
  color: "var(--ttd-ink-dark)",
  lineHeight: 1.6,
};

const PREP_BAR_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  flexWrap: "wrap",
  gap: 6,
  padding: "6px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-well)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-ink-dark)",
};

export interface EventModalChrome {
  readonly headerEmblemUrl: string;
  readonly titleText: string;
  readonly badgeText: string | null;
}

/** Resolves header emblem, localized title, and category badge for `EventDialogueModal`. */
export function resolveEventModalChrome(
  seasonSummary: SeasonSummaryPayload | null,
  activePayload: PendingModalPayload,
  lang: UiLang,
): EventModalChrome {
  const headerEmblemUrl =
    seasonSummary !== null
      ? "/assets/icons/symbols/sym_time.png"
      : activePayload.kind === "mercy"
        ? "/assets/icons/symbols/sym_karma.png"
        : activePayload.kind === "life_over"
          ? "/assets/icons/ui/badge_memorial_tablet.png"
          : activePayload.kind === "perk_picker"
            ? "/assets/ui/ornaments/seal_vermilion.png"
            : "/assets/icons/ui/seal_thien_dao.png";

  const titleText =
    seasonSummary !== null
      ? (seasonSummary.title ?? uiText(lang, `Season Summary — ${seasonSummary.seasonLabel}`, `Tổng Kết Mùa — ${seasonSummary.seasonLabel}`, `本季总结 — ${seasonSummary.seasonLabel}`))
      : activePayload.kind === "event"
        ? activePayload.title
        : activePayload.kind === "mercy"
          ? uiText(lang, "Mercy Decision", "Định Đoạt Sinh Tử", "生杀决断")
          : activePayload.kind === "perk_picker"
            ? uiText(lang, "Destiny Perk Offer", "Cơ Duyên Khí Vận", "天命特质赐予")
            : activePayload.kind === "life_over"
              ? uiText(lang, "A Life Concludes", "Một Đời Khép Lại", "此生已尽")
              : activePayload.kind === "way_glimpse"
                ? uiText(lang, "Dao Way Glimpse", "Cảm Ngộ Đại Đạo", "大道感悟")
                : activePayload.kind === "tribulation_reward"
                  ? uiText(lang, "Tribulation Reward", "Phần Thưởng Độ Kiếp", "渡劫机缘")
                  : uiText(lang, "Event Ledger", "Nhật Ký Sự Kiện", "事件录");

  const badgeText =
    seasonSummary !== null
      ? uiText(lang, "Quiet Season", "Mùa Yên Tĩnh", "静季纪要")
      : activePayload.kind === "event"
        ? uiText(lang, "Chronicle Event", "Biến Cố", "红尘事变")
        : activePayload.kind === "mercy"
          ? uiText(lang, "Mercy", "Định Đoạt", "裁决")
          : activePayload.kind === "perk_picker"
            ? uiText(lang, "Heavenly Mandate", "Thiên Mệnh", "天命")
            : null;

  return { headerEmblemUrl, titleText, badgeText };
}

/** Combat formation prep preset toggle bar shown beneath Talisman Aid on narrative events. */
export function EventPrepOverrideBar({
  prepPreset,
  lang,
  onSelect,
}: {
  readonly prepPreset: "foreseen" | "ambush";
  readonly lang: UiLang;
  readonly onSelect: (slot: "foreseen" | "ambush") => void;
}) {
  return (
    <div style={PREP_BAR_STYLE} data-testid="event-prep-override-bar">
      <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={14} height={14} />
      <strong>{uiText(lang, "Combat Formation Prep:", "Trận Đồ Chuẩn Bị:", "斗法阵图预设：")}</strong>
      {(["foreseen", "ambush"] as const).map((slot) => (
        <button
          key={slot}
          type="button"
          aria-pressed={prepPreset === slot}
          className={`ttd-wood-btn ${prepPreset === slot ? "ttd-tab-active" : ""}`}
          data-testid={`btn-event-prep-${slot}`}
          onClick={() => {
            playUiCue("tab_switch");
            onSelect(slot);
          }}
        >
          {slot === "foreseen"
            ? uiText(lang, "Foreseen Preset", "Trận Chuẩn Bị", "有备阵图")
            : uiText(lang, "Ambush Preset", "Trận Ứng Chiến", "遭遇阵图")}
        </button>
      ))}
    </div>
  );
}

/** Quiet-season summary section with Continue (Enter) action. */
export function SeasonSummarySection({
  summary,
  lang,
  onClose,
}: {
  readonly summary: SeasonSummaryPayload;
  readonly lang: UiLang;
  readonly onClose: () => void;
}) {
  return (
    <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-season-summary">
      <div style={EVENT_BODY_WELL_STYLE}>
        {summary.summaryLines.map((line, i) => (
          <p key={i} style={{ margin: i === 0 ? 0 : "6px 0 0" }}>{line}</p>
        ))}
      </div>
      <div style={{ display: "flex", justifyContent: "flex-end" }}>
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-season-summary-continue" onClick={onClose}>
          {uiText(lang, "Continue (Enter)", "Tiếp tục (Enter)", "继续 (Enter)")}
        </button>
      </div>
    </section>
  );
}

/** Non-event pending routing cards (`none`, `way_glimpse`, `tribulation_reward`, `life_over`). */
export function EventAuxPayloadSection({
  payload,
  loading,
  busy,
  lang,
  onClose,
  onFinalizeSandboxDeath,
}: {
  readonly payload: PendingModalPayload;
  readonly loading: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onClose: () => void;
  readonly onFinalizeSandboxDeath: () => void;
}) {
  if (payload.kind === "none" && !loading) {
    return (
      <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }}>
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
          {uiText(lang, "No pending narrative events, mercy prompts, or perk offers at this moment.", "Hiện không có sự kiện, lựa chọn tha mạng hay cơ duyên chờ xử lý.", "当前无待处理事件、宽恕抉择或天命特质。")}
        </div>
        <div>
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
            {uiText(lang, "Close", "Đóng", "关闭")}
          </button>
        </div>
      </section>
    );
  }
  if (payload.kind === "way_glimpse") {
    return (
      <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-way-glimpse">
        <div style={NOTICE_STYLE}>{uiText(lang, "A Dao Way Glimpse awaits your selection in Đạo Đồ → The Way.", "Cơ duyên cảm ngộ Đại Đạo đang chờ lựa chọn tại Đạo Đồ → Đại Đạo.", "大道感悟正待您于道图 → 大道中抉择。")}</div>
        <div style={FILTER_ROW_STYLE}>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={() => { onClose(); navigateToWindow("dao_do", "", "the_way"); }}>
            {uiText(lang, "Open Đạo Đồ → The Way", "Mở Đạo Đồ → Đại Đạo", "打开道图 → 大道")}
          </button>
        </div>
      </section>
    );
  }
  if (payload.kind === "tribulation_reward") {
    return (
      <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-tribulation-reward">
        <div style={NOTICE_STYLE}>{uiText(lang, "Post-tribulation rewards await selection in the Tribulation sanctuary.", "Phần thưởng sau khi vượt Thiên Kiếp đang chờ chọn tại Thiên Kiếp.", "渡劫后机缘正待您于天劫界面领取。")}</div>
        <div style={FILTER_ROW_STYLE}>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={() => { onClose(); navigateToWindow("tribulation"); }}>
            {uiText(lang, "Open Tribulation", "Mở Thiên Kiếp", "打开天劫界面")}
          </button>
        </div>
      </section>
    );
  }
  if (payload.kind === "life_over") {
    return (
      <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-life-over">
        <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 12px", borderRadius: 2, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-delta-neg)" }}>
          <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={30} height={30} />
          <span>{payload.person_name}: {payload.death_cause}</span>
        </div>
        <div style={FILTER_ROW_STYLE}>
          {payload.sandbox_active && (
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} onClick={onFinalizeSandboxDeath}>
              {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Kiếp Sandbox", "结束沙盒身陨")}
            </button>
          )}
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" onClick={() => { onClose(); navigateToWindow("succession", "", "post_death"); }}>
            {uiText(lang, "Proceed to Succession", "Chuyển Sang Truyền Thừa", "进入传承界面")}
          </button>
        </div>
      </section>
    );
  }
  return null;
}
