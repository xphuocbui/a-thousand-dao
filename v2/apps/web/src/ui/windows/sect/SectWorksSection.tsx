/**
 * Extracted Sect Institutional Works, Policy Levers & Sovereign Priority card (keeps `sect/route.tsx` <= 560 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useState } from "react";
import type { SectView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  dispatchWindowCommand,
  formatLt,
  formatNum,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { trSect } from "./sect_helpers.js";

const SOVEREIGN_PRIORITIES = [
  { id: "defense", en: "Defense", vi: "Phòng thủ", zh: "防御" },
  { id: "expansion", en: "Expansion", vi: "Mở rộng", zh: "扩张" },
  { id: "economy", en: "Economy", vi: "Kinh tế", zh: "经济" },
  { id: "cultivation", en: "Cultivation", vi: "Tu luyện", zh: "修炼" },
  { id: "diplomacy", en: "Diplomacy", vi: "Ngoại giao", zh: "外交" },
  { id: "balanced", en: "Balanced", vi: "Cân bằng", zh: "均衡" },
  { id: "war", en: "War", vi: "Chiến sự", zh: "备战" },
  { id: "treasury", en: "Treasury", vi: "Quốc khố", zh: "国库" },
] as const;

export interface SectWorksSectionProps {
  readonly sectId?: string;
  readonly works: readonly SectView["works"][number][];
  readonly levers: readonly SectView["levers"][number][];
  readonly canLeadSect: boolean;
  readonly isSectHead?: boolean;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Renders active sect construction works, policy lever dials, and Sect Head sovereign priority pin. */
export function SectWorksSection({
  sectId = "",
  works,
  levers,
  canLeadSect,
  isSectHead = false,
  disabledAll,
  lang,
  onRunAction,
}: SectWorksSectionProps) {
  const [priority, setPriority] = useState<string>("defense");

  return (
    <section style={PANEL_CARD_STYLE}>
      <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
        {trSect(lang, "INSTITUTIONAL WORKS & POLICY", "CÔNG TRÌNH & CHÍNH SÁCH", "宗门营造与政令")}
      </div>
      {works.length === 0 && levers.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {trSect(lang, "No active construction works or editable levers.", "Hiện chưa có công trình hay chính sách.", "暂无在建工程或政令。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {works.map((work) => {
            const pct = work.due_lt > 0 ? Math.min(100, (work.saved_lt / work.due_lt) * 100) : 0;
            return (
              <div key={work.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)" }}>
                  <strong>{work.label}</strong>
                  <span style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(work.saved_lt)} / {formatLt(work.due_lt)}</span>
                </div>
                <div style={{ height: 6, backgroundColor: "var(--ttd-lacquer-deep)", borderRadius: 2, overflow: "hidden" }}>
                  <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-cult-bar-fill)" }} />
                </div>
              </div>
            );
          })}
          {levers.map((lever) => (
            <div key={lever.id} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
              <span>{lever.label}</span>
              <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabledAll || !canLeadSect || lever.value <= lever.min}
                  data-testid={`btn-sect-lever-dec-${lever.id}`}
                  onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_lever", lever_id: lever.id, value: -1 }))}
                >
                  −
                </button>
                <span style={{ minWidth: 34, textAlign: "center", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                  {formatNum(lever.value, 2)}
                </span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabledAll || !canLeadSect || lever.value >= lever.max}
                  data-testid={`btn-sect-lever-inc-${lever.id}`}
                  onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_lever", lever_id: lever.id, value: 1 }))}
                >
                  +
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {canLeadSect && (
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            flexWrap: "wrap",
            gap: 6,
            marginTop: 6,
            paddingTop: 6,
            borderTop: "1px solid var(--ttd-parchment-border)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
            {trSect(lang, "Sovereign Priority", "Ưu Tiên Tông Chủ", "宗主方针")}
          </span>
          <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
            <select
              className="ttd-input"
              style={{ flex: "none", width: 124, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
              value={priority}
              disabled={disabledAll || !isSectHead}
              aria-label={trSect(lang, "Sovereign priority", "Ưu tiên tông chủ", "宗主方针")}
              data-testid="sect-sovereign-priority-select"
              onChange={(ev) => setPriority(ev.currentTarget.value)}
            >
              {SOVEREIGN_PRIORITIES.map((p) => (
                <option key={p.id} value={p.id}>
                  {trSect(lang, p.en, p.vi, p.zh)}
                </option>
              ))}
            </select>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-active"
              disabled={disabledAll || !isSectHead}
              title={!isSectHead ? trSect(lang, "Only the Sect Head may pin sovereign priorities.", "Chỉ Tông Chủ mới có quyền định ưu tiên tông môn.", "仅宗主可指定宗门方针。") : undefined}
              data-testid="btn-sect-pin-sovereign-priority"
              onClick={() =>
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "world_misc_op",
                    op: "pin_sovereign_priority",
                    target_id: sectId.length > 0 ? sectId : priority,
                    aux_id: priority,
                    flag: null,
                  }),
                )
              }
            >
              {trSect(lang, "Pin Priority", "Định Ưu Tiên", "定下优先级")}
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
