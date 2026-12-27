/**
 * Dismissible contextual post-fight `Hint` callout card (`V06` P2-15).
 *
 * Matches bottom-center card in v1 `26_combat.png` (`advisor_focus.gd:96-99`),
 * persisted via localStorage so players can dismiss it once with `Got it`.
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { ICON_BADGE_STAR_DAO } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

export const FIGHT_POST_HINT_STORAGE_KEY = "ttd:fight_post_hint_dismissed";

export function readFightPostHintDismissed(): boolean {
  try {
    return typeof localStorage !== "undefined" && localStorage.getItem(FIGHT_POST_HINT_STORAGE_KEY) === "1";
  } catch {
    return false;
  }
}

export function persistFightPostHintDismissed(): void {
  try {
    if (typeof localStorage !== "undefined") {
      localStorage.setItem(FIGHT_POST_HINT_STORAGE_KEY, "1");
    }
  } catch {
    // Ignore storage failures in restricted browser modes.
  }
}

export interface FightPostHintCardProps {
  readonly lang: SupportedUiLocale;
  readonly onOpenWiki: () => void;
  readonly onDismiss: () => void;
}

/** Contextual post-fight onboarding hint anchored bottom-center above the Playback Bar. */
export function FightPostHintCard({ lang, onOpenWiki, onDismiss }: FightPostHintCardProps) {
  return (
    <div className="ttd-fight-post-hint" role="note" data-testid="fight-post-hint">
      <span
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 4,
          padding: "2px 8px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-recess)",
          color: "var(--ttd-brass-bright)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          flexShrink: 0,
        }}
      >
        <img src={ICON_BADGE_STAR_DAO} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        {trFight(lang, "Hint", "Gợi ý", "提示")}
      </span>

      <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)", lineHeight: 1.35 }}>
        {trFight(
          lang,
          "After any fight, open the Post-Fight Autopsy tab to inspect Qi exhaustion timing, ward drain, fatigue, and missed arts.",
          "Sau mỗi trận đấu, mở bảng Phân Tích để xem thời điểm cạn linh lực, tiêu hao hộ thuẫn, kiệt sức và pháp thuật lỡ nhịp.",
          "每次斗法后，打开战后复盘即可查看灵力耗尽时机、护盾耗灵、力竭与未施展的法术。",
        )}
      </span>

      <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexShrink: 0 }}>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ padding: "3px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={onOpenWiki}
          data-testid="btn-fight-hint-wiki"
        >
          {trFight(lang, "Wiki (F1)", "Bách khoa (F1)", "百科 (F1)")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ padding: "3px 10px", fontSize: "var(--ttd-text-xs)" }}
          onClick={onDismiss}
          data-testid="btn-fight-hint-dismiss"
        >
          {trFight(lang, "Got it", "Đã hiểu", "知道了")}
        </button>
      </div>
    </div>
  );
}
