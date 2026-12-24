/**
 * Extracted Sect confirmation dialog (`P0-2`) and Diplomacy action tab
 * (keeps `sect/route.tsx` cleanly under 600 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { SectView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  EntityLink,
  diplomacyColorVar,
  dispatchWindowCommand,
  formatNum,
  humanizeSlug,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { trSect } from "./sect_helpers.js";

export interface SectLeaveConfirmDialogProps {
  readonly sectName: string;
  readonly leaveMode: "amicable" | "desert";
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onChangeMode: (mode: "amicable" | "desert") => void;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** 2-step confirmation dialog preventing 1-click sect expulsion (`C05 P0-2`). */
export function SectLeaveConfirmDialog({
  sectName,
  leaveMode,
  busy,
  lang,
  onChangeMode,
  onCancel,
  onConfirm,
}: SectLeaveConfirmDialogProps) {
  return (
    <section
      style={{ ...PANEL_CARD_STYLE, border: "1.5px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-parchment-light)", gap: 6 }}
      role="alertdialog"
      aria-label={trSect(lang, "Confirm leaving sect", "Xác nhận rời tông môn", "确认离开宗门")}
      data-testid="sect-leave-confirm-dialog"
    >
      <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, color: "var(--ttd-delta-neg)" }}>
        {trSect(lang, `Confirm leaving ${sectName}?`, `Xác nhận rời ${sectName}?`, `确认离开${sectName}？`)}
      </strong>
      <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: 11.5, cursor: "pointer" }}>
        <input type="radio" name="sect-leave-mode" checked={leaveMode === "amicable"} onChange={() => onChangeMode("amicable")} />
        <span>
          {trSect(
            lang,
            "Leave on good terms (default · 0 standing penalty)",
            "Thoái môn êm đẹp (mặc định · 0 trừ uy tín)",
            "体面退出（默认 · 不扣声望）",
          )}
        </span>
      </label>
      <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: 11.5, cursor: "pointer" }}>
        <input type="radio" name="sect-leave-mode" checked={leaveMode === "desert"} onChange={() => onChangeMode("desert")} />
        <span>
          {trSect(
            lang,
            "Desert sect (−40 standing & expulsion mark)",
            "Phản tông (−40 uy tín & bị trục xuất)",
            "叛出宗门（-40声望并记为逐出）",
          )}
        </span>
      </label>
      {leaveMode === "amicable" && (
        <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {trSect(
            lang,
            "Voluntary departure requested. Note: the current server command still marks departures as expulsion until the backend amicable flag is enabled.",
            "Đã chọn thoái môn êm đẹp. Lưu ý: máy chủ hiện tại vẫn tính phạt trục xuất cho tới khi hỗ trợ cờ rời tông tự nguyện.",
            "已选择体面退出。提示：当前服务端命令暂未区分和平退出标志，执行后仍可能记为逐出。",
          )}
        </div>
      )}
      <div style={{ display: "flex", justifyContent: "flex-end", gap: 6 }}>
        <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-sect-leave-cancel" onClick={onCancel}>
          {trSect(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busy}
          data-testid="btn-sect-leave-confirm"
          onClick={onConfirm}
        >
          {trSect(lang, "Confirm Leave", "Xác nhận rời", "确认离开")}
        </button>
      </div>
    </section>
  );
}

export interface SectDiplomacyTabProps {
  readonly data: SectView;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Wars & diplomacy relation list wired to live `sect_diplomacy` commands. */
export function SectDiplomacyTab({
  data,
  busy,
  lang,
  onRunAction,
}: SectDiplomacyTabProps) {
  return (
    <section style={PANEL_CARD_STYLE}>
      <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
        {trSect(lang, "WARS & DIPLOMACY", "CHIẾN SỰ & NGOẠI GIAO", "战事与外交")} ({data.diplomacy.length})
      </div>
      {data.diplomacy.length === 0 ? (
        <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {trSect(lang, "No active treaties or conflicts recorded.", "Chưa có hiệp ước hay xung đột nào.", "暂无条约或冲突记录。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 340, overflowY: "auto" }}>
          {data.diplomacy.slice(0, 30).map((rel) => (
            <div
              key={rel.sect_id}
              style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: 11.5 }}
            >
              <div style={{ flex: 1, minWidth: 0 }}>
                <EntityLink entityKey={rel.sect_id} label={rel.sect_name} targetKind="sect" />
              </div>
              <span style={{ color: diplomacyColorVar(rel.status), fontWeight: 600 }}>{humanizeSlug(rel.status)}</span>
              <span style={{ fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-muted)", minWidth: 28, textAlign: "right" }}>
                {formatNum(rel.relation_score, 0)}
              </span>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !data.player_is_member}
                data-testid={`btn-sect-dip-ally-${rel.sect_id}`}
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_diplomacy", target_sect_id: rel.sect_id, action: "ally" }))}
              >
                {trSect(lang, "Ally", "Kết minh", "结盟")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !data.player_is_member}
                data-testid={`btn-sect-dip-truce-${rel.sect_id}`}
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_diplomacy", target_sect_id: rel.sect_id, action: "truce" }))}
              >
                {trSect(lang, "Truce", "Hưu chiến", "停战")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy || !data.player_is_member}
                data-testid={`btn-sect-dip-war-${rel.sect_id}`}
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_diplomacy", target_sect_id: rel.sect_id, action: "war" }))}
              >
                {trSect(lang, "War", "Khai chiến", "宣战")}
              </button>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}
