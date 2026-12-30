/**
 * Shared readable Song-Ming Trait Pill & Pill List (`T-121`).
 *
 * Guarantees:
 * - WCAG AA `>= 4.5:1` contrast on BOTH dark Rosewood lacquer AND `.ttd-parchment-window`
 *   parchment in both normal and Okabe-Ito colorblind (`data-colorblind="true"`) modes.
 * - Localized human-readable display names (zero raw `snake_case` trait IDs).
 * - Disk-verified trait icon artwork with zero-404 fallback.
 * - Shared Rosewood hover/focus tooltips (`createTooltipTriggerProps`, zero native HTML `title=`).
 * - Strictly zero raw color literals, zero untyped casts, pure LF.
 */

import { useState, type CSSProperties } from "react";
import type { TraitRowDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { TRAIT_ICON_PATHS } from "../windows/wiki/wiki_trait_icons.js";
import { useDocumentColorblind } from "./asset_resolvers.js";
import { humanizeSlug, uiText, type UiLang } from "./panel_styles.js";

export type TraitPillTone = "positive" | "negative" | "notable" | "neutral";
export type TraitPillSurface = "auto" | "lacquer" | "parchment";

export interface TraitPillData {
  readonly id: string;
  readonly name?: string | null;
  readonly category?: string | null;
  readonly tier?: number | null;
  readonly summary?: string | null;
  readonly tone?: TraitPillTone;
}

export interface TraitPillColors {
  readonly bg: string;
  readonly fg: string;
  readonly border: string;
  readonly cbMarker: string;
}

export interface TraitPillProps {
  readonly trait: TraitPillData | TraitRowDto;
  readonly lang?: UiLang;
  readonly surface?: TraitPillSurface;
  readonly colorblind?: boolean;
  readonly compact?: boolean;
  readonly showIcon?: boolean;
  readonly testId?: string;
}

const ROMAN_TIERS: readonly string[] = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"];
const RAW_SNAKE_SLUG_RE = /^(?:trait:)?[a-z][a-z0-9]*(?:_[a-z0-9]+)+$/i;

const POSITIVE_HINT_RE =
  /virtue|boon|blessing|righteous|good|enlighten|favoured|favored|pure|lucky|perfect|tempered|hardened|master|victor|generous|loyal|brave|honest|compassionate|diligent|keen|wise|peaceable|forgiving|steady|calm|patient|just|humble/i;
const NEGATIVE_HINT_RE =
  /flaw|scar|wound|poison|toxin|taint|demon_seed|demon_taint|cracked|frail|blind|maimed|unlucky|ill_starred|cruel|greedy|arrogant|deceitful|wrathful|rage|paranoid|hollow|shaken|disgraced|embittered|dull|slow|lazy|drowns|vengeful|grudge|curse|afflict/i;
const NOTABLE_HINT_RE =
  /bloodline|dao|sword_heart|reborn|tribulation|formation|alchemist|refiner|herbalist|talisman|beast|spirit_eyed|origin|destiny|heaven|legend/i;

/** Formats a trait's human-readable localized label, stripping prefixes/duplicate tier suffixes and never leaking raw `snake_case` IDs. */
export function formatReadableTraitLabel(
  trait: Pick<TraitPillData, "id" | "name">,
  lang: UiLang = "en",
  stripTier = 0,
): string {
  const rawName = typeof trait.name === "string" ? trait.name.trim() : "";
  const rawId = trait.id.trim().replace(/^trait:/i, "");
  const isRawSlugName =
    rawName.length === 0 ||
    RAW_SNAKE_SLUG_RE.test(rawName) ||
    (rawName === rawId && /^[a-z0-9_-]+$/.test(rawName));
  const candidate = !isRawSlugName
    ? rawName
    : humanizeSlug(rawName.length > 0 ? rawName.replace(/^trait:/i, "") : rawId);
  let resolved = candidate.length > 0 ? candidate : uiText(lang, "Trait", "Đặc tính", "特质");
  if (stripTier > 0) {
    const tierNum = Math.trunc(stripTier);
    const roman = ROMAN_TIERS[tierNum] ?? "";
    const patterns = roman.length > 0
      ? [new RegExp(`(?:\\s+|[-_:])${roman}$`), new RegExp(`(?:\\s+|[-_:])${tierNum}$`)]
      : [new RegExp(`(?:\\s+|[-_:])${tierNum}$`)];
    for (const re of patterns) {
      const stripped = resolved.replace(re, "").trim();
      if (stripped.length > 0 && stripped !== resolved) {
        resolved = stripped;
        break;
      }
    }
  }
  if (lang === PSEUDO_LOCALE && !resolved.startsWith("««")) {
    return pseudoTransform(resolved);
  }
  return resolved;
}

/** Resolves a positive integer tier (`0` when untiered) from `tier` or slug/name suffix. */
export function resolveTraitPillTier(trait: Pick<TraitPillData, "id" | "name" | "tier">): number {
  if (typeof trait.tier === "number" && Number.isFinite(trait.tier) && trait.tier > 0) {
    return Math.trunc(trait.tier);
  }
  const idMatch = /(?:_|t)(\d+)$/i.exec(trait.id.trim());
  if (idMatch !== null) {
    const parsed = Number.parseInt(idMatch[1] ?? "0", 10);
    if (parsed >= 1 && parsed <= 10) return parsed;
  }
  const romanMatch = /\b(I|II|III|IV|V)\b$/.exec((trait.name ?? "").trim());
  if (romanMatch !== null) {
    const idx = ROMAN_TIERS.indexOf(romanMatch[1] ?? "");
    if (idx > 0) return idx;
  }
  return 0;
}

/** Classifies a trait into semantic polarity tone (`positive` / `negative` / `notable` / `neutral`). */
export function resolveTraitTone(trait: Pick<TraitPillData, "id" | "category" | "tone">): TraitPillTone {
  if (trait.tone !== undefined) return trait.tone;
  const hay = `${trait.category ?? ""} ${trait.id}`;
  if (NEGATIVE_HINT_RE.test(hay)) return "negative";
  if (POSITIVE_HINT_RE.test(hay)) return "positive";
  if (NOTABLE_HINT_RE.test(hay)) return "notable";
  return "neutral";
}

/**
 * Resolves WCAG AA `>= 4.5:1` semantic CSS token pairs for dark lacquer, parchment, and Okabe-Ito colorblind modes.
 * Never relies on `--ttd-bone` over dark `--ttd-el-chip-bg` (which inverts to unreadable dark-on-dark inside `.ttd-parchment-window`).
 */
export function resolveTraitPillColors(
  tone: TraitPillTone,
  surface: TraitPillSurface = "auto",
): TraitPillColors {
  if (tone === "positive") {
    return {
      bg: "var(--ttd-odds-high-bg)",
      fg: "var(--ttd-odds-high-fg)",
      border: "var(--ttd-odds-high-fg)",
      cbMarker: "+",
    };
  }
  if (tone === "negative") {
    return {
      bg: "var(--ttd-odds-low-bg)",
      fg: "var(--ttd-odds-low-fg)",
      border: "var(--ttd-odds-low-fg)",
      cbMarker: "−",
    };
  }
  if (tone === "notable") {
    return {
      bg: "var(--ttd-odds-mid-bg)",
      fg: "var(--ttd-odds-mid-fg)",
      border: "var(--ttd-brass-line)",
      cbMarker: "◆",
    };
  }
  if (surface === "lacquer") {
    return {
      bg: "var(--ttd-lacquer-deep)",
      fg: "var(--ttd-gold-tab)",
      border: "var(--ttd-brass-bright)",
      cbMarker: "•",
    };
  }
  if (surface === "parchment") {
    return {
      bg: "var(--ttd-parchment-light)",
      fg: "var(--ttd-ink-dark)",
      border: "var(--ttd-sepia-line)",
      cbMarker: "•",
    };
  }
  return {
    bg: "var(--ttd-surface-badge-bg)",
    fg: "var(--ttd-surface-badge-fg)",
    border: "var(--ttd-surface-border)",
    cbMarker: "•",
  };
}

/** Resolves a disk-verified painted trait icon URL with zero-404 fallback to `badge_star_dao.png`. */
export function resolveTraitIconForPill(traitId: string): string {
  const clean = traitId
    .trim()
    .toLowerCase()
    .replace(/^trait:/, "")
    .replace(/[^a-z0-9_]+/g, "_")
    .replace(/^_+|_+$/g, "");
  const direct = TRAIT_ICON_PATHS[clean];
  if (direct !== undefined) return direct;
  const stripped = clean.replace(/_(?:[1-5]|i|ii|iii|iv|v)$/, "");
  return TRAIT_ICON_PATHS[stripped] ?? "/assets/icons/ui/badge_star_dao.png";
}

/** High-contrast localized trait pill with Rosewood tooltip & Okabe-Ito colorblind compatibility. */
export function TraitPill({
  trait,
  lang = "en",
  surface = "auto",
  colorblind,
  compact = false,
  showIcon = true,
  testId,
}: TraitPillProps) {
  const docCb = useDocumentColorblind();
  const isCb = colorblind ?? docCb;
  const tier = resolveTraitPillTier(trait);
  const label = formatReadableTraitLabel(trait, lang, tier);
  const tone = resolveTraitTone(trait);
  const colors = resolveTraitPillColors(tone, surface);
  const roman = tier > 0 ? (ROMAN_TIERS[tier] ?? String(tier)) : "";
  const primaryIcon = resolveTraitIconForPill(trait.id);
  const [failedIconUrl, setFailedIconUrl] = useState<string | null>(null);
  const iconSrc = failedIconUrl === primaryIcon ? "/assets/icons/ui/badge_star_dao.png" : primaryIcon;
  const categoryText =
    typeof trait.category === "string" && trait.category.trim().length > 0
      ? humanizeSlug(trait.category)
      : uiText(lang, "Trait", "Đặc tính", "特质");
  const subtitle = roman.length > 0
    ? `${categoryText} · ${uiText(lang, "Tier", "Bậc", "阶")} ${roman}`
    : categoryText;
  const summaryText =
    typeof trait.summary === "string" && trait.summary.trim().length > 0
      ? trait.summary.trim()
      : `${uiText(lang, "Category", "Nhóm", "类别")}: ${categoryText}`;

  const tipProps = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `trait:${trait.id.replace(/^trait:/i, "")}`,
    inlineFallback: buildInlineTooltip(
      `trait:${trait.id.replace(/^trait:/i, "")}`,
      label,
      summaryText,
      subtitle,
    ),
  });

  const pillStyle: CSSProperties = {
    display: "inline-flex",
    alignItems: "center",
    gap: compact ? 4 : 5,
    padding: compact ? "1px 6px" : "2px 8px",
    borderRadius: 3,
    border: `1px solid ${colors.border}`,
    backgroundColor: colors.bg,
    color: colors.fg,
    fontFamily: "var(--ttd-font-body)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    lineHeight: 1.35,
    whiteSpace: "nowrap",
    maxWidth: "100%",
  };

  return (
    <span
      tabIndex={0}
      style={pillStyle}
      data-testid={testId ?? `trait-pill-${trait.id.replace(/^trait:/i, "")}`}
      data-trait-tone={tone}
      data-trait-surface={surface}
      {...tipProps}
    >
      {showIcon && (
        <img
          src={iconSrc}
          alt=""
          aria-hidden="true"
          width={compact ? 12 : 14}
          height={compact ? 12 : 14}
          onError={() => {
            if (failedIconUrl !== primaryIcon) {
              setFailedIconUrl(primaryIcon);
            }
          }}
          style={{ borderRadius: "50%", objectFit: "cover", flexShrink: 0, display: "block" }}
        />
      )}
      {isCb && tone !== "neutral" && (
        <span aria-hidden="true" data-testid="trait-pill-cb-marker" style={{ fontWeight: 800 }}>
          {colors.cbMarker}
        </span>
      )}
      <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{label}</span>
      {roman.length > 0 && (
        <span
          data-testid={`trait-pill-tier-${trait.id.replace(/^trait:/i, "")}`}
          style={{
            padding: "0 4px",
            borderRadius: 2,
            backgroundColor: "var(--ttd-lacquer-deep)",
            border: "1px solid var(--ttd-brass-bright)",
            color: "var(--ttd-gold-tab)",
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            lineHeight: 1.15,
          }}
        >
          {roman}
        </span>
      )}
    </span>
  );
}

export interface TraitPillListProps {
  readonly traits: readonly (TraitPillData | TraitRowDto)[];
  readonly lang?: UiLang;
  readonly surface?: TraitPillSurface;
  readonly colorblind?: boolean;
  readonly compact?: boolean;
  readonly maxVisible?: number;
  readonly testId?: string;
}

/** Wrapping list of readable `<TraitPill>` items with optional overflow summary badge. */
export function TraitPillList({
  traits,
  lang = "en",
  surface = "auto",
  colorblind,
  compact = false,
  maxVisible,
  testId = "trait-pill-list",
}: TraitPillListProps) {
  if (traits.length === 0) return null;
  const shown = maxVisible !== undefined && maxVisible > 0 ? traits.slice(0, maxVisible) : traits;
  const hidden = maxVisible !== undefined && maxVisible > 0 ? traits.slice(maxVisible) : [];
  const overflowNames = hidden.map((t) => formatReadableTraitLabel(t, lang)).join(", ");
  const overflowColors = resolveTraitPillColors("neutral", surface);
  const overflowTip =
    hidden.length > 0
      ? createTooltipTriggerProps<HTMLSpanElement>({
          entityKey: `ui:trait-list:overflow:${testId}`,
          inlineFallback: buildInlineTooltip(
            `ui:trait-list:overflow:${testId}`,
            uiText(lang, `${hidden.length} more traits`, `Thêm ${hidden.length} đặc tính`, `其余 ${hidden.length} 项特质`),
            overflowNames,
          ),
        })
      : undefined;

  return (
    <div style={{ display: "flex", flexWrap: "wrap", gap: 5, alignItems: "center" }} data-testid={testId}>
      {shown.map((trait) => (
        <TraitPill
          key={trait.id}
          trait={trait}
          lang={lang}
          surface={surface}
          {...(colorblind !== undefined ? { colorblind } : {})}
          compact={compact}
        />
      ))}
      {hidden.length > 0 && (
        <span
          tabIndex={0}
          data-testid={`${testId}-overflow`}
          style={{
            display: "inline-flex",
            alignItems: "center",
            padding: compact ? "1px 6px" : "2px 7px",
            borderRadius: 3,
            border: `1px solid ${overflowColors.border}`,
            backgroundColor: overflowColors.bg,
            color: overflowColors.fg,
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
          }}
          {...(overflowTip ?? {})}
        >
          +{hidden.length}
        </span>
      )}
    </div>
  );
}
