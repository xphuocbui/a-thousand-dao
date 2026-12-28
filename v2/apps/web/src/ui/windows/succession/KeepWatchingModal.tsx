/**
 * Full forfeit-warning `KeepWatchingModal` + starter-watch candidates picker
 * matching v1 `src/ui/windows/succession_screen.gd:2390-2450`.
 */

import { useState } from "react";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import type { ExtendedHeirCandidate, ExtendedSuccessionView } from "./succession_logic.js";

export interface KeepWatchingModalProps {
  readonly data: ExtendedSuccessionView;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCancel: () => void;
  readonly onConfirmDetach: (watchPersonIds: readonly string[]) => void;
}

/** Full Rosewood+Parchment Keep Watching World forfeit-warning modal with starter-watch picker. */
export function KeepWatchingModal({
  data,
  busy,
  lang,
  onCancel,
  onConfirmDetach,
}: KeepWatchingModalProps) {
  const candidates: readonly {
    readonly person_id: string;
    readonly name: string;
    readonly realm_index: number;
    readonly relation: string;
  }[] =
    data.starter_watch_candidates && data.starter_watch_candidates.length > 0
      ? data.starter_watch_candidates.map((c) => ({
          person_id: c.person_id,
          name: c.name,
          realm_index: c.realm_index,
          relation: c.relation ?? "notable",
        }))
      : data.heirs.map((h: ExtendedHeirCandidate) => ({
          person_id: h.person_id,
          name: h.name,
          realm_index: h.realm_index,
          relation: h.relation,
        }));

  const [pickedIds, setPickedIds] = useState<readonly string[]>(() =>
    candidates.slice(0, 3).map((c) => c.person_id),
  );

  const toggleCandidate = (pid: string): void => {
    setPickedIds((prev) =>
      prev.includes(pid) ? prev.filter((id) => id !== pid) : [...prev, pid],
    );
  };

  return (
    <div
      role="dialog"
      aria-modal="true"
      data-testid="keep-watching-modal"
      style={{
        position: "fixed",
        inset: 0,
        zIndex: 80,
        backgroundColor: "var(--ttd-backdrop)",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        padding: 16,
      }}
      onClick={onCancel}
    >
      <div
        className="ttd-kit-frame-window"
        style={{
          width: "min(580px, 94vw)",
          backgroundColor: "var(--ttd-lacquer-header)",
          border: "2px solid var(--ttd-brass-bright)",
          borderRadius: 4,
          overflow: "hidden",
          display: "flex",
          flexDirection: "column",
        }}
        onClick={(ev) => ev.stopPropagation()}
      >
        <header
          style={{
            padding: "10px 14px",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            color: "var(--ttd-gold-tab)",
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
            {uiText(lang, "KEEP WATCHING THIS WORLD?", "TIẾP TỤC QUAN SÁT THẾ GIỚI NÀY?", "继续观世（观察者模式）？")}
          </strong>
          <button type="button" className="ttd-chrome-btn" onClick={onCancel} aria-label="Close">
            ×
          </button>
        </header>

        <div
          style={{
            padding: "12px 14px",
            backgroundColor: "var(--ttd-parchment-base)",
            color: "var(--ttd-ink-dark)",
            display: "flex",
            flexDirection: "column",
            gap: 10,
          }}
        >
          <div
            role="alert"
            data-testid="keep-watching-forfeit-warning"
            style={{
              padding: "8px 10px",
              borderRadius: 2,
              border: "1.5px solid var(--ttd-cinnabar)",
              backgroundColor: "var(--ttd-parchment-recess)",
              color: "var(--ttd-cinnabar)",
              fontWeight: 700,
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            {uiText(
              lang,
              "PENDING HEIR SUCCESSION WILL BE PERMANENTLY FORFEITED",
              "QUYỀN KẾ THỪA HẬU DUỆ SẼ BỊ TỪ BỎ VĨNH VIỄN",
              "待定继承权将被永久放弃",
            )}
          </div>

          <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
            {uiText(
              lang,
              "Detaching into Observer Mode relinquishes mortal control permanently so you may watch realms, sects, and surviving figures unfold across the centuries.",
              "Chuyển sang chế độ Quan Sát sẽ từ bỏ vĩnh viễn điều khiển phàm nhân để dõi theo thế cục và các nhân vật còn lại qua nhiều thế kỷ.",
              "脱离进入观察者模式将永久放弃凡人控制权，以上帝视角观望宗门与故人兴衰。",
            )}
          </p>

          <hr style={FILIGREE_RULE_STYLE} />

          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
              {uiText(
                lang,
                `Starter Watchlist Candidates (${pickedIds.length} selected)`,
                `Nhân Vật Theo Dõi Khởi Đầu (đã chọn ${pickedIds.length})`,
                `初始关注人物（已选 ${pickedIds.length}）`,
              )}
            </strong>
            {candidates.length === 0 ? (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "No surviving heirs to pre-pin — you can pin any cultivator from the Character Finder.", "Chưa có hậu duệ nào để ghim sẵn — có thể chọn từ Danh Sách Nhân Vật.", "暂无在世继承人可预关注，可在人物名录中随时关注。")}
              </span>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 170, overflowY: "auto" }}>
                {candidates.map((cand) => {
                  const checked = pickedIds.includes(cand.person_id);
                  return (
                    <button
                      key={cand.person_id}
                      type="button"
                      data-testid={`btn-watch-candidate-${cand.person_id}`}
                      onClick={() => toggleCandidate(cand.person_id)}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "space-between",
                        gap: 8,
                        padding: "5px 8px",
                        borderRadius: 2,
                        border: `${checked ? 1.5 : 1}px solid ${checked ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                        backgroundColor: checked ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-light)",
                        color: "var(--ttd-ink-dark)",
                        fontSize: "var(--ttd-text-xs)",
                        cursor: "pointer",
                      }}
                    >
                      <span>
                        <strong>{checked ? "✓ " : "○ "}{cand.name}</strong> · {formatRealm(cand.realm_index, lang)}
                      </span>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(cand.relation)}</span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          <div style={{ ...FILTER_ROW_STYLE, justifyContent: "flex-end", marginTop: 4 }}>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy}
              data-testid="btn-keep-watching-cancel"
              onClick={onCancel}
            >
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy}
              data-testid="btn-keep-watching-confirm"
              onClick={() => onConfirmDetach(pickedIds)}
            >
              {uiText(lang, "Forfeit Succession & Keep Watching", "Từ Bỏ Kế Vị & Quan Sát", "放弃继承并观世")}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
