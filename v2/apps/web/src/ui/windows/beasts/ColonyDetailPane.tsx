/**
 * v1-faithful 4-inset Insect Colony detail inspector (`BST-10`).
 *
 * Sections:
 * 1. `Selected Colony` (`64x64` icon socket, species, optional realm suffix, mode pill).
 * 2. `Care & Upkeep` (mode selector, wake confirm, LT substitute toggle).
 * 3. `Swarm Deployment` (population bar, deploy/wake toggle, breed target).
 * 4. `Colony Actions` (evolve swarm + material picker, cull, disband).
 */

import type { CSSProperties, ReactNode } from "react";
import type { InsectColonyDto } from "@ttd/bridge-types";
import {
  formatNum,
  formatRealm,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { formatColonyRealmSuffix, getColonyEvolveMinCount, resolveInsectIcon } from "./beasts_logic.js";

export interface ColonyDetailPaneProps {
  readonly colony: InsectColonyDto;
  readonly lang: UiLang;
  readonly careSlot: ReactNode;
  readonly deploySlot: ReactNode;
  readonly actionsSlot: ReactNode;
  readonly materialsSlot?: ReactNode;
}

const INSET_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: "8px 10px",
};

const INSET_TITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  color: "var(--ttd-ink-dark)",
};

/** 4-inset right-hand inspector for the currently selected Insect Colony. */
export function ColonyDetailPane({
  colony,
  lang,
  careSlot,
  deploySlot,
  actionsSlot,
  materialsSlot,
}: ColonyDetailPaneProps) {
  const evolveTarget = getColonyEvolveMinCount(colony.realm_index ?? 0);
  const swarmPct =
    evolveTarget === null
      ? 100
      : Math.max(0, Math.min(100, (colony.population / evolveTarget) * 100));

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }}
      data-testid={`colony-detail-${colony.colony_id}`}
    >
      {/* Inset 1: Selected Colony */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Selected Colony", "Trùng Bầy Đang Chọn", "已选虫群")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", gap: 12, alignItems: "center" }}>
          <div
            style={{
              width: 64,
              height: 64,
              borderRadius: 2,
              flexShrink: 0,
              border: "2px solid var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              overflow: "hidden",
            }}
          >
            <img
              src={resolveInsectIcon(colony.species)}
              alt={colony.name}
              width={54}
              height={54}
              decoding="sync"
              style={{ width: 54, height: 54, objectFit: "contain" }}
            />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
            <h3
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-heading)",
                fontWeight: 700,
                color: "var(--ttd-ink-dark)",
              }}
            >
              {colony.name}
            </h3>
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              {humanizeSlug(colony.species)}
              {formatColonyRealmSuffix(colony.realm_index ?? null, (idx) => formatRealm(idx, lang))}
              {" · "}
              {formatNum(colony.population, 0)} {uiText(lang, "swarm", "cá thể", "只")}
            </div>
          </div>
        </div>
      </section>

      {/* Inset 2: Care & Upkeep */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Care & Upkeep", "Chăm Sóc & Duy Trì", "照料与供养")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {careSlot}
      </section>

      {/* Inset 3: Swarm Deployment */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Swarm Deployment", "Triển Khai Trùng Bầy", "虫群部署")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          <span>{uiText(lang, "Swarm Progress", "Tiến độ bầy trùng", "虫群规模进度")}</span>
          <span>
            {formatNum(colony.population, 0)}
            {evolveTarget !== null ? ` / ${formatNum(evolveTarget, 0)}` : ` (${uiText(lang, "Max Tier", "Cấp tối đa", "满阶")})`}
          </span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
          <div style={{ width: `${swarmPct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} />
        </div>
        {deploySlot}
      </section>

      {/* Inset 4: Colony Actions */}
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>
          {uiText(lang, "Colony Actions", "Thao Tác Trùng Bầy", "虫群操作")}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {actionsSlot}
        {materialsSlot}
      </section>
    </div>
  );
}
