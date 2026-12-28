/**
 * Reusable painted trait medallion chip with verified `assets/icons/traits/` artwork
 * and Art Bible `var(--ttd-el-chip-bg)` bottom-right Roman-numeral tier badge.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw checkmarks.
 */

import { useState } from "react";
import type { TraitRowDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trChar } from "./character_helpers.js";
import { formatTraitTierRoman, resolveTraitIconUrl, resolveTraitTier } from "./character_trait_catalog.js";

export interface TraitMedallionChipProps {
  readonly trait: TraitRowDto & { readonly tier?: number | null; readonly summary?: string | null };
  readonly size: number;
  readonly lang: UiLang;
}

/** Painted trait medallion chip with verified artwork and bottom-right Roman tier badge. */
export function TraitMedallionChip({ trait, size, lang }: TraitMedallionChipProps) {
  const primarySrc = resolveTraitIconUrl(trait.id);
  const [src, setSrc] = useState(primarySrc);
  const tier = resolveTraitTier(trait);
  const roman = formatTraitTierRoman(tier);
  const subtitle =
    roman.length > 0
      ? `${trait.category} · ${trChar(lang, "Tier", "Bậc", "阶")} ${roman}`
      : trait.category;

  return (
    <div
      tabIndex={0}
      data-testid={`trait-chip-${trait.id}`}
      {...createTooltipTriggerProps({
        entityKey: `trait:${trait.id}`,
        inlineFallback: buildInlineTooltip(
          `trait:${trait.id}`,
          trait.name,
          trait.summary ?? `${trChar(lang, "Category", "Nhóm", "类别")}: ${trait.category}`,
          subtitle,
        ),
      })}
      style={{
        position: "relative",
        width: size,
        height: size,
        borderRadius: "50%",
        border: "2px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-lacquer-bg)",
        color: "var(--ttd-gold-text)",
        display: "inline-flex",
        alignItems: "center",
        justifyContent: "center",
        overflow: "visible",
        boxShadow: "0 1px 2px var(--ttd-shadow)",
        flexShrink: 0,
      }}
    >
      <img
        src={src}
        alt={trait.name}
        width={Math.max(20, size - 6)}
        height={Math.max(20, size - 6)}
        decoding="sync"
        onError={() => {
          if (src !== "/assets/icons/ui/badge_star_dao.png") {
            setSrc("/assets/icons/ui/badge_star_dao.png");
          }
        }}
        style={{
          width: Math.max(20, size - 6),
          height: Math.max(20, size - 6),
          borderRadius: "50%",
          objectFit: "cover",
          display: "block",
        }}
      />
      {roman.length > 0 && (
        <span
          data-testid={`trait-tier-${trait.id}`}
          style={{
            position: "absolute",
            right: -3,
            bottom: -2,
            minWidth: 16,
            padding: "0 3px",
            borderRadius: 2,
            border: "1px solid var(--ttd-el-chip-border)",
            backgroundColor: "var(--ttd-el-chip-bg)",
            color: "var(--ttd-gold-tab)",
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            lineHeight: 1.2,
            textAlign: "center",
          }}
        >
          {roman}
        </span>
      )}
    </div>
  );
}
