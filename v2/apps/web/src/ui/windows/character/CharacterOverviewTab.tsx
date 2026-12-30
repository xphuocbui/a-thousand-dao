/**
 * Overview tab matching v1 `06_character.png` (`V07`):
 * - Outer `#D9C9A3` recessed parchment ground (`CHAR_GROUND_STYLE`).
 * - Left column (`270px`, `180px` compact): realm portrait, dark rosewood nameplate, `THIÊN PHÚ` 2×3.
 * - Right column: `CULTIVATION` (`54×54` crest, brass bar, inline `<CharacterBreakthroughPanel />`
 *   when at bottleneck), `TRAITS` (real artwork + Roman tier badges), side-by-side `LINH CĂN`
 *   (with variant root cards) & `VITALS` (with 1-click Quick Heal pills), and `CÔNG PHÁP`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useRef, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { formatNum, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  canMutatePlayerCharacter,
  computeFlooredCultivationPct,
  computeFlooredLifespanMetrics,
  resolveCharContainerLayoutMode,
  useContainerWidth,
} from "./character_display_helpers.js";
import {
  computeLevelCostFromSpec,
  findStatTotal,
  formatCharRealm,
  formatStageLabel,
  getCachedRealmLadderSpecs,
  loadRealmLadderSpecs,
  realmIconUrl,
  trChar,
  type RealmLadderSpec,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  charGaugeTroughStyle,
  charRealmCrestSocketStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import { CharacterBreakthroughPanel } from "./CharacterBreakthroughPanel.js";
import { CharacterOverviewLeftCol } from "./CharacterOverviewLeftCol.js";
import { CharacterOverviewMidCards } from "./CharacterOverviewMidCards.js";
import { CharacterOverviewCongPhapCard } from "./CharacterOverviewCongPhapCard.js";

export interface CharacterOverviewTabProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly observerMode?: boolean;
}

function readViewportSize(): { readonly width: number; readonly height: number } {
  if (typeof window === "undefined") return { width: 1920, height: 1080 };
  return { width: window.innerWidth, height: window.innerHeight };
}

/** Exact v1 `06_character.png` two-column Overview layout rendered on matte aged parchment. */
export function CharacterOverviewTab({
  data,
  lang,
  locked = false,
  observerMode = false,
}: CharacterOverviewTabProps) {
  const rootRef = useRef<HTMLDivElement | null>(null);
  const containerWidth = useContainerWidth(rootRef);
  const [realmSpecs, setRealmSpecs] = useState<readonly RealmLadderSpec[] | null>(() =>
    getCachedRealmLadderSpecs(),
  );
  const [viewport, setViewport] = useState(readViewportSize);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = () => setViewport(readViewportSize());
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  const layoutMode = resolveCharContainerLayoutMode(containerWidth, viewport.width, viewport.height);
  const isStacked = containerWidth > 0 && containerWidth < 620;

  useEffect(() => {
    if (realmSpecs !== null) return undefined;
    let cancelled = false;
    void loadRealmLadderSpecs().then((loaded) => {
      if (!cancelled) setRealmSpecs(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [realmSpecs]);

  const isCompact = layoutMode === "compact";
  const isMid = layoutMode === "mid";
  const crestPx = isCompact ? 34 : isMid ? 44 : 46;
  const barH = isCompact ? 10 : isMid ? 12 : 15;

  const realmLabel = formatCharRealm(data.realm_index, lang);
  const stageText = formatStageLabel(data.stage, lang);
  const cultSpeedBonus = findStatTotal(data, "cultivation_speed_pct") ?? 0;

  const viewLayerReq = findStatTotal(data, "tu_vi_req");
  const viewRate = findStatTotal(data, "tu_vi_rate_season");
  const ladderLayerReq = computeLevelCostFromSpec(realmSpecs, data.realm_index, data.level);
  const layerReq = viewLayerReq !== null && viewLayerReq > 0 ? viewLayerReq : ladderLayerReq;
  const specForRealm =
    realmSpecs !== null && realmSpecs.length > 0
      ? realmSpecs[Math.max(0, Math.min(realmSpecs.length - 1, Math.trunc(data.realm_index)))]
      : undefined;
  const seasonRate =
    viewRate !== null && viewRate > 0
      ? viewRate
      : specForRealm !== undefined && specForRealm.base_rate > 0
        ? specForRealm.base_rate * (1 + cultSpeedBonus / 100)
        : null;
  const tuViPct =
    layerReq !== null && layerReq > 0 ? Math.max(0, Math.min(100, (data.tu_vi / layerReq) * 100)) : 0;
  const tuViPctFloor = computeFlooredCultivationPct(data.tu_vi, layerReq);
  const lifeFloor = computeFlooredLifespanMetrics(data.age, data.lifespan_max);
  const remaining = layerReq !== null ? Math.max(0, layerReq - data.tu_vi) : null;
  const seasonsLeft =
    remaining !== null && seasonRate !== null && seasonRate > 0
      ? remaining <= 0
        ? 0
        : Math.ceil(remaining / seasonRate)
      : null;

  const layerNum = Math.max(1, data.level);
  const canMutate = canMutatePlayerCharacter(data, observerMode);
  const isAtBottleneck = canMutate && data.stage >= 3;

  const cultTooltipLines = [
    `${trChar(lang, "Tu vi", "Tu vi", "修为")}: ${formatNum(data.tu_vi, 1)}${layerReq !== null ? ` / ${formatNum(layerReq, 1)} (${tuViPctFloor}%)` : ""}`,
    seasonRate !== null
      ? `${trChar(lang, "Seasonal gain", "Tốc độ mỗi mùa", "每季增益")}: +${formatNum(seasonRate, 2)}${cultSpeedBonus !== 0 ? ` (${cultSpeedBonus > 0 ? "+" : ""}${formatNum(cultSpeedBonus, 1)}%)` : ""}`
      : "",
    seasonsLeft !== null
      ? seasonsLeft === 0
        ? trChar(lang, "Bottleneck reached — ready to break through.", "Đã chạm bình cảnh — có thể đột phá.", "已达瓶颈，可尝试突破。")
        : trChar(lang, `Estimated seasons remaining: ${seasonsLeft}`, `Ước tính còn ${seasonsLeft} mùa`, `预计还需 ${seasonsLeft} 季`)
      : "",
  ]
    .filter((s) => s.length > 0)
    .join(" · ");

  const cultTooltipProps = createTooltipTriggerProps({
    entityKey: `ui:char:cult:${data.person_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:char:cult:${data.person_id}`,
      trChar(lang, "Cultivation Progress", "Tiến Độ Tu Luyện", "修炼进度"),
      cultTooltipLines,
      `${realmLabel} · ${stageText}`,
    ),
  });

  return (
    <div ref={rootRef} style={CHAR_GROUND_STYLE} data-testid="character-overview-tab" data-layout-mode={layoutMode}>
      <div
        style={{
          display: "grid",
          gridTemplateColumns: isStacked ? "minmax(0, 1fr)" : isCompact ? "180px minmax(0, 1fr)" : "270px minmax(0, 1fr)",
          gap: isCompact ? 6 : 8,
          alignItems: "start",
        }}
      >
        <CharacterOverviewLeftCol data={data} lang={lang} layoutMode={layoutMode} />

        {/* RIGHT COLUMN: CULTIVATION + TRAITS + (LINH CĂN | VITALS) + CÔNG PHÁP */}
        <div style={{ display: "flex", flexDirection: "column", gap: 3, minWidth: 0 }}>
          {/* 1. CULTIVATION */}
          <section style={{ ...CHAR_INSET_STYLE, padding: isCompact ? "4px 8px" : "4px 10px", gap: 2 }}>
            <div style={CHAR_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/hud/res_cultivation.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                {trChar(lang, "CULTIVATION", "TU LUYỆN", "修炼")}
              </span>
            </div>
            <BrassDivider height={6} />

            <div style={{ display: "flex", alignItems: "center", gap: isCompact ? 8 : 10 }}>
              <span style={charRealmCrestSocketStyle(crestPx)}>
                <img
                  src={realmIconUrl(data.realm_index)}
                  alt=""
                  width={Math.round(crestPx * 0.72)}
                  height={Math.round(crestPx * 0.72)}
                  decoding="sync"
                  style={{ objectFit: "contain" }}
                />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div
                  style={{
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: isCompact ? "var(--ttd-text-body)" : "var(--ttd-text-heading)",
                    fontWeight: 600,
                    color: "var(--ttd-ink-dark)",
                    lineHeight: 1.15,
                  }}
                >
                  {realmLabel} · {stageText} · {trChar(lang, "Layer", "Tầng", "层")} {layerNum}
                </div>
                <div
                  style={{
                    fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                    color: "var(--ttd-ink-muted)",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                >
                  {data.sect_name ?? trChar(lang, "Loose Cultivator", "Tán tu", "散修")} ·{" "}
                  {trChar(lang, "age", "tuổi", "岁")} {formatNum(lifeFloor.ageFloor, 0)} / {formatNum(lifeFloor.maxFloor, 0)}
                  {data.location_name !== null ? ` · ${data.location_name}` : ""}
                </div>
              </div>
            </div>

            <div
              style={charGaugeTroughStyle(barH)}
              role="progressbar"
              tabIndex={0}
              aria-valuenow={tuViPctFloor}
              aria-valuemin={0}
              aria-valuemax={100}
              {...cultTooltipProps}
            >
              <div
                style={{
                  width: `${tuViPct}%`,
                  height: "100%",
                  backgroundColor: "var(--ttd-brass-bright)",
                  transition: "width 0.2s ease",
                }}
              />
            </div>

            <div
              style={{
                display: "flex",
                flexWrap: "wrap",
                alignItems: "center",
                gap: 5,
                fontSize: isCompact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)",
                color: "var(--ttd-ink-dark)",
                fontVariantNumeric: "tabular-nums",
                lineHeight: 1.15,
              }}
              tabIndex={0}
              {...cultTooltipProps}
            >
              <img src="/assets/icons/hud/res_cultivation.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              <span data-testid="overview-cultivation-readout">
                <strong>{trChar(lang, "Tu vi", "Tu vi", "修为")}</strong>{" "}
                {layerReq !== null
                  ? `${formatNum(data.tu_vi, 1)} / ${formatNum(layerReq, 1)} (${tuViPctFloor}%)`
                  : formatNum(data.tu_vi, 1)}
              </span>
              {seasonRate !== null && (
                <span style={{ color: "var(--ttd-delta-pos)", fontWeight: 700 }}>
                  · +{formatNum(seasonRate, 2)} {trChar(lang, "a season here", "mỗi mùa tại đây", "每季此处")}
                </span>
              )}
              {seasonsLeft !== null && (
                <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-muted)" }}>
                  ·
                  <img src="/assets/icons/symbols/sym_time.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                  {seasonsLeft === 0
                    ? trChar(lang, "ready for breakthrough", "sẵn sàng đột phá", "可尝试突破")
                    : seasonsLeft === 1
                      ? trChar(lang, "next level in 1 season", "còn 1 mùa", "1 季后进阶")
                      : trChar(lang, `next level in ${seasonsLeft} seasons`, `còn ${seasonsLeft} mùa`, `${seasonsLeft} 季后进阶`)}
                </span>
              )}
            </div>

            {isAtBottleneck && (
              <CharacterBreakthroughPanel
                data={data}
                layerReq={layerReq}
                isFull={seasonsLeft === 0 || tuViPctFloor >= 100}
                lang={lang}
                locked={locked}
              />
            )}
          </section>

          <CharacterOverviewMidCards
            data={data}
            lang={lang}
            layoutMode={layoutMode}
            containerWidth={containerWidth}
            locked={locked}
            observerMode={observerMode}
          />

          <CharacterOverviewCongPhapCard
            data={data}
            lang={lang}
            containerWidth={containerWidth}
            locked={locked}
            observerMode={observerMode}
          />
        </div>
      </div>
    </div>
  );
}
