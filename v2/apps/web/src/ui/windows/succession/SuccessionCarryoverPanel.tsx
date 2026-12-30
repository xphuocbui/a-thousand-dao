/** What the next life keeps besides the estate (`T-022`): Codex, past lives, Karma and known lands. */

import type { CodexStateView } from "@ttd/bridge-types";
import { NOTICE_STYLE, formatNum, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";

export interface SuccessionCarryoverPanelProps {
  readonly codex: CodexStateView | null;
  readonly pastLivesCount: number;
  /** Karma left after the selected path is paid for, or `null` while unknown. */
  readonly karmaAfter: number | null;
  readonly lang: UiLang;
}

/** Lists carryover from live Codex and Succession data; a count still loading shows a dash. */
export function SuccessionCarryoverPanel({ codex, pastLivesCount, karmaAfter, lang }: SuccessionCarryoverPanelProps) {
  const unlocked = codex?.achievement_rows.filter((row) => row.unlocked).length ?? null;
  const rows: readonly (readonly [string, string, string])[] = [
    [
      "codex",
      uiText(lang, "Codex entries recorded", "Mục Điển Tịch đã ghi", "典籍已录条目"),
      codex !== null ? `${formatNum(codex.discovered_count, 0)} / ${formatNum(codex.total_count, 0)}` : "—",
    ],
    [
      "achievements",
      uiText(lang, "Achievements", "Thành tựu", "成就"),
      codex !== null ? `${unlocked} / ${codex.achievements_total}` : "—",
    ],
    ["past-lives", uiText(lang, "Past lives before this one", "Tiền kiếp trước đời này", "此世之前的前世"), String(pastLivesCount)],
    [
      "karma",
      uiText(lang, "Karma left after this choice", "Nghiệp còn lại sau lựa chọn này", "此选择后剩余业力"),
      karmaAfter !== null ? String(karmaAfter) : "—",
    ],
  ];
  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
      data-testid="succession-carryover-panel"
    >
      <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
        {uiText(lang, "CARRIED INTO THE NEXT LIFE", "MANG SANG KIẾP SAU", "带入来世")}
      </strong>
      <hr style={FILIGREE_RULE_STYLE} />
      <dl style={{ margin: 0, display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }}>
        {rows.map(([key, label, value]) => (
          <div key={key} style={{ display: "flex", justifyContent: "space-between", gap: 10 }}>
            <dt style={{ color: "var(--ttd-ink-muted)" }}>{label}</dt>
            <dd data-testid={`succession-carryover-${key}`} style={{ margin: 0, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{value}</dd>
          </div>
        ))}
      </dl>
      {codex?.eligibility_ok === false && (
        <div style={NOTICE_STYLE} data-testid="succession-carryover-ineligible">
          {uiText(
            lang,
            "This life does not write to the Codex. Earlier entries are kept, but its new achievements and secrets are not added.",
            "Đời này không được ghi vào Điển Tịch. Mục cũ vẫn giữ, nhưng thành tựu và bí mật mới không được thêm.",
            "此世不录入典籍。旧录保留，但此世新得成就与秘辛不予收录。",
          )}
        </div>
      )}
      <p style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="succession-carryover-geography">
        {uiText(
          lang,
          "The lands everyone knows stay on your map. Hidden places, crossings and clues found only in this life must be found again.",
          "Những vùng đất ai cũng biết vẫn còn trên bản đồ. Chốn ẩn mật, lối đi và manh mối chỉ đời này tìm ra sẽ phải tìm lại.",
          "世人皆知之地仍留于舆图。仅此世寻得的隐秘之所、通路与线索，须重新寻访。",
        )}
      </p>
    </section>
  );
}
