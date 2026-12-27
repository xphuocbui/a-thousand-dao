/**
 * Left column of `CharacterOverviewTab` matching v1 `06_character.png` (`V07`):
 * - `270px` fixed column (`180px` compact `<1500px`).
 * - Realm-framed portrait (`266px` full / `228px` mid / `118px` compact).
 * - Full-width `36px` `#2A1A12` / `2px` brass `HeadingLabel` nameplate (`Cormorant Garamond`).
 * - `THIÊN PHÚ` inset (`tp_khi_van.png` + `10px` `BrassDivider`) with 2×3 recessed tiles:
 *   `minHeight: 44`, `20×20` socket, `12px` label, `16px` espresso value line 2, `12px` grade line 3.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { warmImageUrls, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  TALENT_SPECS,
  findStatTotal,
  iconSocketStyle,
  qualityGrade,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_INSET_STYLE,
  CHAR_NAME_PLAQUE_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  type CharLayoutMode,
} from "./character_styles.js";
import { BrassDivider, CharacterPortraitFrame } from "./CharacterPortraitFrame.js";

export interface CharacterOverviewLeftColProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly layoutMode: CharLayoutMode;
}

/** v1-parity left column containing the realm portrait, carved name plaque, and `THIÊN PHÚ` 2×3 grid. */
export function CharacterOverviewLeftCol({
  data,
  lang,
  layoutMode,
}: CharacterOverviewLeftColProps) {
  const isCompact = layoutMode === "compact";
  const tileMinH = isCompact ? 38 : 44;
  const socketPx = isCompact ? 18 : 20;
  const iconPx = isCompact ? 15 : 17;
  const hasNickname = data.nickname !== null && data.nickname.trim().length > 0;

  useEffect(() => {
    void warmImageUrls(["/assets/icons/ui/tp_khi_van.png", ...TALENT_SPECS.map((s) => s.icon)]);
  }, []);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, minWidth: 0 }}>
      <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <CharacterPortraitFrame data={data} layoutMode={layoutMode} />
        <div
          style={{
            ...CHAR_NAME_PLAQUE_STYLE,
            minHeight: isCompact ? 28 : 36,
            fontSize: isCompact ? "var(--ttd-text-small)" : "var(--ttd-text-large)",
          }}
          data-testid="character-name"
          {...(hasNickname
            ? createTooltipTriggerProps({
                entityKey: `ui:char:name:${data.person_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:char:name:${data.person_id}`,
                  data.name,
                  `“${data.nickname!.trim()}”`,
                ),
              })
            : {})}
        >
          {data.name}
        </div>
      </div>

      <section style={{ ...CHAR_INSET_STYLE, padding: isCompact ? "5px 6px" : "6px 8px", gap: 4 }}>
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img
              src="/assets/icons/ui/tp_khi_van.png"
              alt=""
              width={isCompact ? 14 : 16}
              height={isCompact ? 14 : 16}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
            {trChar(lang, "THIÊN PHÚ", "THIÊN PHÚ", "天赋")}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
          {TALENT_SPECS.map((spec) => {
            const statRow = data.stats.find((s) => s.key === spec.key);
            const rawVal = findStatTotal(data, spec.key);
            const displayVal = rawVal !== null && rawVal > 0 ? Math.round(rawVal) : null;
            const grade = displayVal !== null ? qualityGrade(displayVal, lang) : null;
            const specLabel =
              lang === "vi" ? spec.viLabel : lang === "zh_CN" ? spec.zhLabel : spec.enLabel;
            const tipKey = `ui:char:talent:${spec.key}`;
            const tipBody =
              displayVal !== null
                ? `${spec.glossEn}: ${displayVal}${grade !== null ? ` (${grade.label})` : ""}`
                : trChar(
                    lang,
                    `${spec.glossEn}: awaiting full stat sync`,
                    `${spec.viLabel}: chờ đồng bộ chỉ số`,
                    `${spec.zhLabel}：等待数据同步`,
                  );
            return (
              <div
                key={spec.key}
                tabIndex={0}
                style={{
                  ...CHAR_TILE_STYLE,
                  minHeight: tileMinH,
                  padding: isCompact ? "4px 5px" : "4px 6px",
                  alignItems: "flex-start",
                  gap: 6,
                }}
                {...createTooltipTriggerProps({
                  entityKey: tipKey,
                  inlineFallback: {
                    key: tipKey,
                    title: specLabel,
                    subtitle: spec.glossEn,
                    body_markup: tipBody,
                    breakdown: statRow?.breakdown ?? null,
                    wiki_slug: null,
                  },
                })}
              >
                <span style={{ ...iconSocketStyle(socketPx), marginTop: 2 }}>
                  <img
                    src={spec.icon}
                    alt=""
                    width={iconPx}
                    height={iconPx}
                    decoding="sync"
                    style={{ objectFit: "contain" }}
                  />
                </span>
                <div style={{ display: "flex", flexDirection: "column", minWidth: 0, flex: 1, gap: 1 }}>
                  <span
                    style={{
                      fontSize: "var(--ttd-text-compact)",
                      fontWeight: 700,
                      color: "var(--ttd-ink-dark)",
                      lineHeight: 1.15,
                      whiteSpace: "nowrap",
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                    }}
                  >
                    {specLabel}
                  </span>
                  <span
                    style={{
                      fontSize: isCompact ? "var(--ttd-text-small)" : "var(--ttd-text-body)",
                      fontWeight: 700,
                      color: "var(--ttd-ink-dark)",
                      fontVariantNumeric: "tabular-nums",
                      lineHeight: 1.15,
                    }}
                  >
                    {displayVal !== null ? displayVal : "—"}
                  </span>
                  {grade !== null && (
                    <span
                      style={{
                        fontSize: "var(--ttd-text-compact)",
                        fontWeight: 700,
                        color: grade.colorVar,
                        lineHeight: 1.1,
                      }}
                    >
                      {grade.label}
                    </span>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      </section>
    </div>
  );
}
