/**
 * Talisman Arsenal (Phù Khố) & Wards/Guards (Hộ Thân) tabs for Talisman Hall.
 */

import { useState } from "react";
import type { ItemCardDto, TalismanDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  humanizeSlug,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  GUARD_OPTIONS,
  TALISMAN_CARD_STYLE,
  TALISMAN_SOCKET_STYLE,
  VALID_UTILITY_CONTEXTS,
  resolveTalismanIcon,
} from "./talisman_helpers.js";

export interface TalismanArsenalTabProps {
  readonly data: TalismanDetailView;
  readonly patternScrolls: readonly ItemCardDto[];
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
  ) => Promise<void>;
}

/** Displays all known/locked talisman patterns with real painted icons and study/slot actions. */
export function TalismanArsenalTab({
  data,
  patternScrolls,
  busyCmd,
  lang,
  onRunAction,
}: TalismanArsenalTabProps) {
  const useCb = isDocumentColorblind();
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Talisman Arsenal & Patterns", "Phù Khố & Đồ Phổ")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.patterns.length}</span>
      </h3>
      {data.patterns.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No talisman patterns loaded.", "Chưa có phù đồ nào.")}
        </div>
      ) : (
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))",
            gap: 8,
          }}
        >
          {data.patterns.map((pat) => (
            <div key={pat.pattern_id} style={TALISMAN_CARD_STYLE} data-testid={`talisman-pattern-${pat.pattern_id}`}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                  <div style={TALISMAN_SOCKET_STYLE}>
                    <img
                      src={resolveTalismanIcon(pat.pattern_id, pat.is_phu_bao, pat.element)}
                      alt={pat.name}
                      width={34}
                      height={34}
                      style={{ objectFit: "contain" }}
                    />
                  </div>
                  <div style={{ minWidth: 0 }}>
                    <strong style={{ color: pat.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                      {pat.name}
                    </strong>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      <img src={resolveElementIcon(pat.element, useCb)} alt="" aria-hidden="true" width={12} height={12} />
                      <span>{humanizeSlug(pat.element)} · T{pat.tier}</span>
                    </div>
                  </div>
                </div>
                <span style={PILL_BADGE_STYLE}>
                  {pat.is_phu_bao ? "Phù Bảo" : pat.known ? uiText(lang, "Known", "Đã học") : uiText(lang, "Locked", "Khóa")}
                </span>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd}
                  onClick={() =>
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "craft_action",
                          action: "craft",
                          recipe_id: pat.pattern_id,
                          qty: 1,
                          target_item_id: null,
                        }),
                      "seal_glow",
                      "sfx_talisman_brush_seal",
                    )
                  }
                >
                  {uiText(lang, "Draw", "Họa phù")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  onClick={() =>
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "craft_action",
                          action: "slot_talisman",
                          recipe_id: pat.pattern_id,
                          qty: 1,
                          target_item_id: null,
                        }),
                      "talisman",
                      "craft_talisman",
                    )
                  }
                >
                  {uiText(lang, "Slot", "Gắn ô")}
                </button>
                {(() => {
                  const scroll =
                    patternScrolls.find((s) => s.template_id === pat.pattern_id) ?? null;
                  return (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd || scroll === null}
                      title={
                        scroll === null
                          ? uiText(lang, "Requires owning the matching pattern scroll.", "Cần sở hữu quyển phù đồ tương ứng.")
                          : undefined
                      }
                      onClick={() => {
                        if (scroll === null) return;
                        void onRunAction(() =>
                          dispatchWindowCommand({
                            kind: "talisman_op",
                            op: "learn_talisman_pattern",
                            pattern_id: pat.pattern_id,
                            item_id: scroll.id,
                            slot_index: null,
                            flag: null,
                          }),
                        );
                      }}
                    >
                      {uiText(lang, "Study", "Lĩnh ngộ")}
                    </button>
                  );
                })()}
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

/** Displays owned talismans, charge meters, utility toggles, and guard trigger rules. */
export function TalismanGuardsTab({
  data,
  busyCmd,
  lang,
  onRunAction,
}: TalismanArsenalTabProps) {
  const [contexts, setContexts] = useState<Readonly<Record<string, string>>>({});
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Wards, Guards & Owned Talismans", "Hộ Thân & Phù Đang Giữ")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.talismans.length}</span>
      </h3>
      {data.talismans.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="talismans-owned-empty">
          {uiText(lang, "No crafted talismans in inventory yet.", "Chưa có lá phù nào trong hành trang.")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {data.talismans.map((tal, idx) => {
            const chargePct =
              tal.max_charges > 0
                ? Math.max(0, Math.min(100, Math.round((tal.charges / tal.max_charges) * 100)))
                : 0;
            return (
              <div key={tal.item_id} style={TALISMAN_CARD_STYLE} data-testid={`talisman-item-${tal.item_id}`}>
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <div style={TALISMAN_SOCKET_STYLE}>
                      <img
                        src={resolveTalismanIcon(tal.item_id, tal.is_phu_bao)}
                        alt={tal.name}
                        width={34}
                        height={34}
                        style={{ objectFit: "contain" }}
                      />
                    </div>
                    <div>
                      <strong style={{ color: tal.is_phu_bao ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                        {tal.name}
                      </strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {tal.is_phu_bao ? "Phù Bảo" : uiText(lang, "Talisman", "Bùa chú")}
                      </div>
                    </div>
                  </div>
                  <span style={PILL_BADGE_STYLE}>
                    {tal.charges}/{tal.max_charges}
                  </span>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
                  <div
                    style={{
                      height: "100%",
                      width: `${chargePct}%`,
                      backgroundColor: tal.active ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)",
                      borderRadius: 2,
                    }}
                  />
                </div>
                <div style={FILTER_ROW_STYLE}>
                  <select
                    className="ttd-input"
                    style={{ flex: "none", width: 120 }}
                    value={contexts[tal.item_id] ?? "shield"}
                    aria-label={`Utility context for ${tal.name}`}
                    onChange={(ev) =>
                      setContexts((prev) => ({ ...prev, [tal.item_id]: ev.target.value }))
                    }
                  >
                    {VALID_UTILITY_CONTEXTS.map((ctx) => (
                      <option key={ctx} value={ctx}>
                        {humanizeSlug(ctx)}
                      </option>
                    ))}
                  </select>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${tal.active ? "ttd-btn-active" : ""}`}
                    disabled={busyCmd}
                    onClick={() => {
                      const utilCtx = contexts[tal.item_id] ?? "shield";
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "talisman_op",
                            op: "toggle_utility_talisman",
                            pattern_id: utilCtx,
                            item_id: tal.item_id,
                            slot_index: idx,
                            flag: !tal.active,
                          }),
                        "talisman",
                      );
                    }}
                  >
                    {tal.active ? uiText(lang, "Active", "Đang bật") : uiText(lang, "Standby", "Tạm nghỉ")}
                  </button>
                  <select
                    className="ttd-input"
                    value={tal.guard_rule ?? "auto"}
                    aria-label={`Guard rule for ${tal.name}`}
                    onChange={(ev) =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "talisman_op",
                          op: "set_talisman_guard",
                          pattern_id: ev.target.value,
                          item_id: tal.item_id,
                          slot_index: idx,
                          flag: null,
                        }),
                      )
                    }
                  >
                    {GUARD_OPTIONS.map((g) => (
                      <option key={g} value={g}>
                        {humanizeSlug(g)}
                      </option>
                    ))}
                  </select>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
