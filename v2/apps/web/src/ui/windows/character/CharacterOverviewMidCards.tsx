/**
 * Middle cards of `CharacterOverviewTab` matching v1 `06_character.png` (`V07`):
 * - `TRAITS` inset with real trait artwork (`TraitMedallionChip`) + bottom-right `#0B0D10`
 *   Roman-numeral tier badge (`I`, `II`, `III`...).
 * - `LINH CĂN · <TIER> · X<SPEED>` inset + recessed Variant Root cards (purity, origin, effect lines).
 * - `VITALS` inset via `<CharacterOverviewVitalsCard />`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  formatNum,
  isDocumentColorblind,
  resolveElementIcon,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import { createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ELEMENT_ROOT_SPECS,
  VITAL_ICON_URLS,
  describeSpiritRootTier,
  findStatTotal,
  formatAccentedSlug,
  qualityGrade,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  charGaugeTroughStyle,
  type CharLayoutMode,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import { TraitMedallionChip } from "./CharacterTraitChip.js";
import { CharacterOverviewVitalsCard } from "./CharacterOverviewVitalsCard.js";
import { VARIANT_ROOT_CATALOG, localizeVariantOrigin } from "./character_trait_catalog.js";

export interface CharacterOverviewMidCardsProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly layoutMode: CharLayoutMode;
  readonly containerWidth?: number;
  readonly locked?: boolean;
  readonly observerMode?: boolean;
}

/** v1-parity `TRAITS` box + side-by-side `LINH CĂN` and `VITALS` section cards. */
export function CharacterOverviewMidCards({
  data,
  lang,
  layoutMode,
  containerWidth = 0,
  locked = false,
  observerMode = false,
}: CharacterOverviewMidCardsProps) {
  const isCompact = layoutMode === "compact";
  const isMid = layoutMode === "mid";
  const isNarrowMid = containerWidth > 0 && containerWidth < 700;
  const rootBarH = isCompact ? 10 : isMid ? 12 : 14;
  const traitChipPx = isCompact ? 32 : isMid ? 38 : 44;

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/badge_star_dao.png",
      "/assets/icons/ui/seal_way_keystoned.png",
      "/assets/icons/hud/res_lifespan.png",
      ...ELEMENT_ROOT_SPECS.map((el) => el.icon),
      ...Object.values(VITAL_ICON_URLS),
    ]);
  }, []);

  const hasLiveRoots = ELEMENT_ROOT_SPECS.some(
    (el) => findStatTotal(data, `linh_can_${el.key}`) !== null,
  );
  const activeRoots = ELEMENT_ROOT_SPECS.filter(
    (el) => (findStatTotal(data, `linh_can_${el.key}`) ?? 0) > 0,
  );
  const activeElementText = data.cong_phap
    .flatMap((cp) => cp.elements)
    .join(" ")
    .toLowerCase();

  const rootCountForTitle = hasLiveRoots
    ? activeRoots.length
    : ELEMENT_ROOT_SPECS.filter(
        (el) =>
          activeElementText.includes(el.key) ||
          activeElementText.includes(el.enHint.toLowerCase()) ||
          activeElementText.includes(el.label.toLowerCase()),
      ).length;
  const rootTier = describeSpiritRootTier(rootCountForTitle, lang);
  const rootsHeading =
    rootCountForTitle > 0
      ? `${trChar(lang, "LINH CĂN", "LINH CĂN", "灵根")} · ${rootTier.label} · ×${rootTier.speedMult.toFixed(2)}`
      : trChar(lang, "LINH CĂN", "LINH CĂN", "灵根");

  const traitsEmptyNote = trChar(
    lang,
    "None yet: deeds and fate give traits as your life goes on.",
    "Chưa có: hành trạng và cơ duyên sẽ ban đặc tính theo thời gian.",
    "暂无：历经红尘机缘后渐得特质。",
  );

  return (
    <>
      {isCompact && data.traits.length === 0 ? (
        <section
          style={{
            ...CHAR_INSET_STYLE,
            padding: "4px 8px",
            flexDirection: "row",
            alignItems: "center",
            gap: 6,
          }}
        >
          <span
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-compact)",
              fontWeight: 700,
              letterSpacing: "0.05em",
              color: "var(--ttd-ink-dark)",
            }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {trChar(lang, "TRAITS", "ĐẶC TÍNH", "特质")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            · {traitsEmptyNote}
          </span>
        </section>
      ) : (
        <section style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "TRAITS", "ĐẶC TÍNH", "特质")}
            </span>
          </div>
          <BrassDivider height={6} />
          {data.traits.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: 0, lineHeight: 1.2 }}>
              {traitsEmptyNote}
            </div>
          ) : (
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              {data.traits.map((tr) => (
                <TraitMedallionChip
                  key={`${tr.category}-${tr.id}`}
                  trait={tr}
                  size={traitChipPx}
                  lang={lang}
                />
              ))}
            </div>
          )}
        </section>
      )}

      <div
        style={{
          display: "grid",
          gridTemplateColumns: isNarrowMid ? "minmax(0, 1fr)" : "minmax(0, 1.05fr) minmax(0, 0.95fr)",
          gap: 6,
          alignItems: "stretch",
        }}
      >
        <section style={{ ...CHAR_INSET_STYLE, padding: "3px 9px", gap: 2 }}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              <img src="/assets/icons/ui/seal_way_keystoned.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
              {rootsHeading}
            </span>
          </div>
          <BrassDivider height={6} />
          <div style={{ display: "flex", flexDirection: "column", gap: 3, flex: 1, justifyContent: "center" }}>
            {ELEMENT_ROOT_SPECS.map((el) => {
              const livePurity = findStatTotal(data, `linh_can_${el.key}`);
              const matched = hasLiveRoots
                ? (livePurity ?? 0) > 0
                : activeElementText.includes(el.key) ||
                  activeElementText.includes(el.enHint.toLowerCase()) ||
                  activeElementText.includes(el.label.toLowerCase());
              const displayPurity =
                livePurity !== null && livePurity > 0 ? Math.round(livePurity) : null;
              const rootGrade = displayPurity !== null ? qualityGrade(displayPurity, lang) : null;
              const elLabel = lang === "zh_CN" ? el.zhLabel : el.label;
              const affBonus = findStatTotal(data, "element_affinity_pct");
              const fillPct =
                displayPurity !== null
                  ? Math.max(4, Math.min(100, displayPurity))
                  : matched
                    ? Math.max(28, Math.min(92, 48 + (affBonus ?? 0)))
                    : 0;
              return (
                <div
                  key={el.key}
                  tabIndex={0}
                  style={{
                    display: "grid",
                    gridTemplateColumns: `${isCompact ? 16 : 20}px ${isCompact ? 38 : 52}px minmax(0, 1fr) 74px`,
                    alignItems: "center",
                    gap: isCompact ? 4 : 6,
                    fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                  }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:char:root:${el.key}`,
                    inlineFallback: {
                      key: `ui:char:root:${el.key}`,
                      title: `${elLabel} (${el.enHint})`,
                      subtitle: trChar(lang, "Spirit Root", "Linh Căn", "灵根"),
                      body_markup:
                        displayPurity !== null
                          ? `${trChar(lang, "Purity", "Độ tinh thuần", "纯度")}: ${displayPurity} (${rootGrade?.label ?? ""})`
                          : matched
                            ? trChar(lang, "Attuned spiritual root", "Linh căn tương hợp", "灵根相合")
                            : trChar(lang, "Absent innate root", "Chưa có linh căn hệ này", "无此灵根"),
                      breakdown: data.stats.find((s) => s.key === `linh_can_${el.key}`)?.breakdown ?? null,
                      wiki_slug: null,
                    },
                  })}
                >
                  <img
                    src={resolveElementIcon(el.key, isDocumentColorblind())}
                    alt=""
                    width={isCompact ? 16 : 20}
                    height={isCompact ? 16 : 20}
                    decoding="sync"
                    style={{ objectFit: "contain", opacity: matched ? 1 : 0.45 }}
                  />
                  <span style={{ color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)", fontWeight: matched ? 700 : 500, opacity: matched ? 1 : 0.6 }}>
                    {elLabel}
                  </span>
                  <div style={charGaugeTroughStyle(rootBarH)}>
                    {fillPct > 0 && (
                      <div style={{ width: `${fillPct}%`, height: "100%", backgroundColor: el.barColorVar }} />
                    )}
                  </div>
                  <span
                    style={{
                      textAlign: "right",
                      fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                      color: matched ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                      fontVariantNumeric: "tabular-nums",
                      whiteSpace: "nowrap",
                    }}
                  >
                    {displayPurity !== null ? (
                      <>
                        <strong>{displayPurity}</strong>{" "}
                        <span style={{ color: rootGrade?.colorVar ?? "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                          {rootGrade?.label}
                        </span>
                      </>
                    ) : matched ? (
                      trChar(lang, "Att.", "Hợp", "合")
                    ) : (
                      "—"
                    )}
                  </span>
                </div>
              );
            })}
          </div>

          {data.qualified_variant_elems.length > 0 && (
            <div
              style={{ display: "flex", flexDirection: "column", gap: 4, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}
              data-testid="character-variant-roots"
            >
              {data.qualified_variant_elems.map((rawElem) => {
                const key = rawElem.trim().toLowerCase().replace(/[\s-]+/g, "_");
                const meta = VARIANT_ROOT_CATALOG[key];
                const purity = findStatTotal(data, `linh_can_${key}`) ?? findStatTotal(data, `variant_${key}`);
                const purityNum = purity !== null && purity > 0 ? Math.round(purity) : null;
                const displayName = meta !== undefined
                  ? trChar(lang, meta.enName, meta.viName, meta.zhName)
                  : formatAccentedSlug(rawElem);
                const originText = meta !== undefined ? localizeVariantOrigin(meta.origin, lang) : trChar(lang, "Variant", "Biến dị", "变异");
                const descText = meta !== undefined ? trChar(lang, meta.descEn, meta.descVi, meta.descZh) : "";
                return (
                  <div
                    key={rawElem}
                    data-testid={`variant-root-card-${key}`}
                    style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2, padding: "4px 6px" }}
                  >
                    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, width: "100%" }}>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, fontSize: "var(--ttd-text-compact)" }}>
                        <img src={resolveElementIcon(key, isDocumentColorblind())} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                        {displayName}
                      </span>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                        {originText}
                        {purityNum !== null ? ` · ${trChar(lang, "Purity", "Thuần", "纯度")} ${purityNum}` : ""}
                      </span>
                    </div>
                    {descText.length > 0 && (
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.2 }}>
                        {descText}
                      </div>
                    )}
                    {meta !== undefined && meta.effects.length > 0 && (
                      <div style={{ display: "flex", flexWrap: "wrap", gap: "2px 8px", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-pos)", fontWeight: 600 }}>
                        {meta.effects.map((fx, i) => {
                          const statLbl = trChar(lang, fx.statLabelEn, fx.statLabelVi, fx.statLabelZh);
                          const valStr =
                            purityNum !== null
                              ? `+${formatNum(fx.perPurity * purityNum, 1)}${fx.unit}`
                              : `+${formatNum(fx.perPurity, 2)}${fx.unit}/${trChar(lang, "pt", "điểm", "点")}`;
                          return <span key={i}>{statLbl} {valStr}</span>;
                        })}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </section>

        <CharacterOverviewVitalsCard
          data={data}
          lang={lang}
          layoutMode={layoutMode}
          locked={locked}
          observerMode={observerMode}
        />
      </div>
    </>
  );
}
