/**
 * Temper, Nurture, Tier-Raise & Natal Attunement bench for Refining (`refining/`).
 */

import type { RefiningItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { REFINING_SOCKET_STYLE } from "./refining_helpers.js";

export interface RefiningItemsTabProps {
  readonly items: readonly RefiningItemDto[];
  readonly selectedMaterials: readonly string[];
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
  ) => Promise<void>;
}

/** Renders the Temper & Nurture item upgrade bench with real painted artifact sockets. */
export function RefiningItemsTab({
  items,
  selectedMaterials,
  busyCmd,
  lang,
  onRunAction,
}: RefiningItemsTabProps) {
  return (
    <section style={SECTION_STYLE} data-testid="refining-items-panel">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Owned Artifacts & Upgrade Bench", "Pháp Bảo & Đài Nâng Cấp")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{items.length}</span>
      </h3>
      {items.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No eligible items found in inventory.", "Chưa có vật phẩm phù hợp trong hành trang.")}
        </div>
      ) : (
        <div style={LIST_STACK_STYLE}>
          {items.map((it) => (
            <div
              key={it.item_id}
              style={{
                display: "flex",
                flexWrap: "wrap",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                padding: "8px 10px",
                border: `1px solid ${it.is_natal ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <div style={{ display: "flex", alignItems: "center", gap: 9, minWidth: 190 }}>
                <div style={REFINING_SOCKET_STYLE}>
                  <img
                    src={resolveItemIcon(it.item_id, "artifact", null, it.grade)}
                    alt={it.name}
                    width={32}
                    height={32}
                    style={{ objectFit: "contain" }}
                  />
                </div>
                <div>
                  <strong style={{ color: it.is_natal ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                    {it.name} {it.is_natal ? "★" : ""}
                  </strong>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {it.item_id} · T{it.tier} · G{it.grade}
                  </div>
                </div>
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
                          action: "tier_raise",
                          recipe_id: it.item_id,
                          qty: 1,
                          target_item_id: it.item_id,
                        }),
                      "craft_masterwork",
                      "craft_forge",
                    )
                  }
                >
                  {uiText(lang, "Tier Raise", "Thăng bậc")}
                </button>
                {(
                  [
                    ["commission_tier_raise", "Commission", "Ủy thác"],
                    ["temper_affixes", "Temper", "Tôi luyện"],
                    ["elevate_grade", "Elevate", "Thăng phẩm"],
                    ["reattune_masterwork_art", "Reattune", "Điều âm"],
                    ["nurture", "Nurture", "Ôn dưỡng"],
                    ["attune_natal", "Natal", "Bản mệnh"],
                  ] as const
                ).map(([op, en, vi]) => (
                  <button
                    key={op}
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "refining_op",
                            op,
                            item_id: it.item_id,
                            recipe_id: null,
                            tier: it.tier + 1,
                            material_ids: [...selectedMaterials],
                            extra_key: null,
                          }),
                        "refining",
                        "craft_forge",
                      )
                    }
                  >
                    {uiText(lang, en, vi)}
                  </button>
                ))}
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}
