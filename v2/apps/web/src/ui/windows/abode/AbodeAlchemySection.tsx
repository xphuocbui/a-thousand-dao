/**
 * In-place Alchemy Cauldron embedded inside Cave Abode (`abode/`, audit #22).
 *
 * Reuses `RefiningAlchemyTab` directly so Abode shares identical category filters
 * (`All` / `Ready` / `Breakthrough` / `Cultivation` / `Recovery`), batch quantity stepper,
 * and `DualFurnaceSelect` second pill selector.
 */

import { useMemo } from "react";
import type { InventoryView, RefiningDetailView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  uiText,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { RefiningAlchemyTab } from "../refining/RefiningAlchemyTab.js";
import { isAlchemyRecipe } from "../refining/refining_helpers.js";

export interface AbodeAlchemySectionProps {
  readonly dualFurnaceUnlocked?: boolean | undefined;
  readonly lang: UiLang;
  readonly busyCmd: boolean;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ) => Promise<void>;
}

/** Embeds the full Alchemy Cauldron inside Cave Abode with category filters, batch stepper, and Dual-Furnace. */
export function AbodeAlchemySection({
  dualFurnaceUnlocked,
  lang,
  busyCmd,
  onRunAction,
}: AbodeAlchemySectionProps) {
  const refQuery = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    "abode_refining_detail",
    { kind: "refining_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "abode_alchemy_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );

  const alchemyRecipes = useMemo(
    () => (refQuery.data?.recipes ?? []).filter(isAlchemyRecipe),
    [refQuery.data?.recipes],
  );
  const invItems = invQuery.data?.items ?? [];
  const readyCount = alchemyRecipes.filter((r) => r.known).length;

  return (
    <section id="abode-sec-alchemy" className="ttd-abode-inset" data-testid="abode-alchemy-section">
      <h3 className="ttd-abode-section-h3">
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img
            src="/assets/icons/buildings/alchemy_hall.png"
            alt=""
            aria-hidden="true"
            width={18}
            height={18}
            decoding="sync"
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "Alchemy Cauldron (In-Place)", "Lò Luyện Đan Tại Phủ", "洞府丹炉")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(
            lang,
            `Ready: ${readyCount}/${alchemyRecipes.length}`,
            `Sẵn sàng: ${readyCount}/${alchemyRecipes.length}`,
            `可炼 ${readyCount}/${alchemyRecipes.length}`,
          )}
        </span>
      </h3>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

      {refQuery.loading && refQuery.data === null ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Warming cauldron...", "Đang nhóm lửa đan lò...", "正在起炉温丹...")}
        </div>
      ) : (
        <RefiningAlchemyTab
          recipes={alchemyRecipes}
          invItems={invItems}
          dualFurnaceUnlocked={dualFurnaceUnlocked === true}
          onFilterChange={() => undefined}
          busyCmd={busyCmd}
          lang={lang}
          onRunAction={async (fn) => {
            await onRunAction(fn, "abode_heal");
            refQuery.refetch();
            invQuery.refetch();
          }}
        />
      )}
    </section>
  );
}
