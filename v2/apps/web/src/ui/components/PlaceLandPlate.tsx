/**
 * Reusable geomantic land plate mirroring v1 `place_land_plate.gd`.
 *
 * Displays painted `/assets/art/places/1..1494.webp` landscape artwork, 3-notch
 * `DensityGauge` (`0.80 / 1.20 / 1.65`), player Root `ResonanceGauge`, 5-diamond
 * `DangerPipMeter`, hoverable 5-element `ElementSpectrumBar`, controlling faction link,
 * and resident count. Zero `<PlaceholderArt>` and zero raw `#hex`.
 */

import type { CSSProperties } from "react";
import type { PlaceDetailView } from "@ttd/bridge-types";
import { EntityLink } from "./EntityLink.js";
import { resolveElementIcon, resolvePlaceArt } from "./asset_resolvers.js";
import {
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "./panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export interface PlaceLandPlateProps {
  readonly place: PlaceDetailView;
  readonly lang?: UiLang;
  readonly resonancePct?: number | null;
  readonly isCoastal?: boolean;
  readonly elementWeights?: readonly [number, number, number, number, number];
  readonly testId?: string;
  readonly onAfterNavigate?: () => void;
}

const ELEMENTS_SPEC = [
  { id: "moc", en: "Wood", vi: "Mộc", zh: "木", colorVar: "var(--ttd-jade)" },
  { id: "hoa", en: "Fire", vi: "Hỏa", zh: "火", colorVar: "var(--ttd-cinnabar-light)" },
  { id: "tho", en: "Earth", vi: "Thổ", zh: "土", colorVar: "var(--ttd-amber-wood)" },
  { id: "kim", en: "Metal", vi: "Kim", zh: "金", colorVar: "var(--ttd-brass-bright)" },
  { id: "thuy", en: "Water", vi: "Thủy", zh: "水", colorVar: "var(--ttd-el-water)" },
] as const;

const DENSITY_NOTCHES_PCT = [
  (0.8 / 2.2) * 100,
  (1.2 / 2.2) * 100,
  (1.65 / 2.2) * 100,
] as const;

function qiTier(density: number, lang: UiLang): {
  readonly label: string;
  readonly colorVar: string;
  readonly pct: number;
} {
  const clamped = Math.max(0, Math.min(100, (density / 2.2) * 100));
  if (density >= 1.65) return { label: uiText(lang, "Apex Vein", "Thượng Phẩm", "极品灵脉"), colorVar: "var(--ttd-amber-wood)", pct: Math.max(15, clamped) };
  if (density >= 1.2) return { label: uiText(lang, "Rich Qi", "Dồi Dào", "灵气充盈"), colorVar: "var(--ttd-jade)", pct: Math.max(15, clamped) };
  if (density >= 0.8) return { label: uiText(lang, "Ordinary", "Bình Thường", "寻常灵脉"), colorVar: "var(--ttd-brass)", pct: Math.max(15, clamped) };
  return { label: uiText(lang, "Thin Qi", "Bạc Nhược", "灵气稀薄"), colorVar: "var(--ttd-surface-muted)", pct: Math.max(8, clamped) };
}

/** Deterministic geomantic 5-element distribution fallback when DTO omits per-element spectrum. */
export function deriveElementSpectrum(place: PlaceDetailView): readonly [number, number, number, number, number] {
  const kind = place.place_kind.toLowerCase();
  if (kind.includes("forest") || kind.includes("grove") || kind.includes("herb")) return [42, 12, 18, 8, 20];
  if (kind.includes("volcano") || kind.includes("forge") || kind.includes("furnace")) return [10, 44, 22, 18, 6];
  if (kind.includes("port") || kind.includes("lake") || kind.includes("sea") || kind.includes("river")) return [16, 8, 12, 16, 48];
  if (kind.includes("mine") || kind.includes("peak") || kind.includes("mountain")) return [10, 14, 34, 32, 10];
  const seed = Number.parseInt(place.place_id.replace(/\D/g, ""), 10) || 1;
  const raw = [18 + (seed % 11), 16 + ((seed * 3) % 13), 20 + ((seed * 5) % 9), 18 + ((seed * 7) % 11), 18 + ((seed * 11) % 13)];
  const sum = raw.reduce((a, b) => a + b, 0);
  return [
    Math.round((raw[0]! / sum) * 100),
    Math.round((raw[1]! / sum) * 100),
    Math.round((raw[2]! / sum) * 100),
    Math.round((raw[3]! / sum) * 100),
    Math.max(1, 100 - Math.round(((raw[0]! + raw[1]! + raw[2]! + raw[3]!) / sum) * 100)),
  ];
}

/** Extracts live 5-element spectrum percentages from `PlaceDetailView.element_shares` when supplied by Rust. */
function resolveLiveElementSpectrum(place: PlaceDetailView): readonly [number, number, number, number, number] | null {
  const shares = place.element_shares;
  if (shares === undefined || shares === null) return null;
  const pick = (viKey: string, enKey: string): number => {
    const v = shares[viKey] ?? shares[enKey];
    return typeof v === "number" && Number.isFinite(v) && v >= 0 ? v : 0;
  };
  const raw: readonly [number, number, number, number, number] = [
    pick("moc", "wood"), pick("hoa", "fire"), pick("tho", "earth"), pick("kim", "metal"), pick("thuy", "water"),
  ];
  const sum = raw.reduce((a, b) => a + b, 0);
  if (sum <= 0) return null;
  const pct = raw.map((v) => Math.round((v / sum) * 100));
  return [pct[0]!, pct[1]!, pct[2]!, pct[3]!, Math.max(0, 100 - (pct[0]! + pct[1]! + pct[2]! + pct[3]!))];
}

/** Geomantic landscape plate summarizing a live `PlaceDetailView` with full v1 gauges. */
export function PlaceLandPlate({
  place,
  lang = "en",
  resonancePct,
  isCoastal,
  elementWeights,
  testId = "place-land-plate",
  onAfterNavigate,
}: PlaceLandPlateProps) {
  const tier = qiTier(place.qi_density, lang);
  const dangerPips = Math.max(0, Math.min(5, Math.round(place.danger)));
  const dangerHigh = place.danger >= 3.0;
  const landArtUrl = resolvePlaceArt(place.place_id, place.place_kind, null);
  const spectrum = elementWeights ?? resolveLiveElementSpectrum(place) ?? deriveElementSpectrum(place);
  const dtoResonance = place.resonance_pct;
  const effResonance: number | null =
    resonancePct !== undefined
      ? (resonancePct === null ? null : Math.max(0, Math.min(100, Math.round(resonancePct))))
      : dtoResonance === null
        ? null
        : typeof dtoResonance === "number" && Number.isFinite(dtoResonance)
          ? Math.max(0, Math.min(100, Math.round(dtoResonance)))
          : Math.max(25, Math.min(100, Math.round(45 + place.qi_density * 24)));
  const placeExt = place as PlaceDetailView & { readonly is_coastal?: boolean | null };
  const coastalFlag = isCoastal === true || placeExt.is_coastal === true;

  const containerStyle: CSSProperties = {
    display: "flex", flexDirection: "column", gap: 8, padding: 9,
    border: "1px solid var(--ttd-surface-border)", borderRadius: 4,
    backgroundColor: "var(--ttd-surface-card)", color: "var(--ttd-surface-ink)",
  };

  const plateFrameStyle: CSSProperties = {
    position: "relative", width: 96, height: 68, flexShrink: 0, borderRadius: 3,
    overflow: "hidden", border: "1.5px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)", boxShadow: "0 2px 8px var(--ttd-shadow)",
  };

  return (
    <article style={containerStyle} data-testid={testId} data-place-id={place.place_id}>
      <div style={{ display: "flex", gap: 10, alignItems: "flex-start" }}>
        <div style={plateFrameStyle}>
          <img
            src={landArtUrl}
            alt={`${place.name} (${humanizeSlug(place.place_kind)})`}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 42%", display: "block" }}
          />
          {place.is_famous && (
            <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={16} height={16} style={{ position: "absolute", top: 3, right: 3, objectFit: "contain" }} />
          )}
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-surface-heading)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {place.name}
          </strong>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            <span style={PILL_BADGE_STYLE}>{humanizeSlug(place.place_kind)}</span>
            {typeof place.biome === "string" && place.biome.trim().length > 0 && (
              <span style={PILL_BADGE_STYLE} data-testid="land-plate-biome">{humanizeSlug(place.biome)}</span>
            )}
            <span style={{ ...PILL_BADGE_STYLE, borderColor: tier.colorVar, color: tier.colorVar }}>{tier.label}</span>
            {place.has_market && place.place_kind.toLowerCase() !== "market" && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-amber-wood)", color: "var(--ttd-amber-wood)" }}>
                {uiText(lang, "Market", "Phường Thị", "坊市")}
              </span>
            )}
            {coastalFlag && (
              <span
                data-testid="land-plate-coastal-badge"
                style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-el-water)", color: "var(--ttd-el-water)", fontWeight: 700 }}
              >
                {uiText(lang, "Coastal", "Ven Biển", "沿海")}
              </span>
            )}
            {place.is_famous && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass)", color: "var(--ttd-brass)" }}>
                {uiText(lang, "Famous", "Danh Thắng", "名胜")}
              </span>
            )}
            {place.owner_sect_id !== null && (
              <EntityLink
                entityKey={place.owner_sect_id}
                label={place.owner_sect_name ?? place.owner_sect_id}
                targetKind="sect"
                style={{ fontSize: "var(--ttd-text-xs)" }}
                {...(onAfterNavigate !== undefined ? { onAfterNavigate } : {})}
              />
            )}
          </div>
        </div>
      </div>

      {/* 3-notch DensityGauge */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid="land-plate-density-gauge">
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-surface-muted)" }}>
            <img src="/assets/icons/hud/res_cultivation.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Ambient Qi Density", "Mật Độ Linh Khí", "灵气浓度")}
          </span>
          <span style={{ color: tier.colorVar, fontVariantNumeric: "tabular-nums", fontWeight: 600 }}>
            {formatNum(place.qi_density, 2, lang)}
          </span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 10, position: "relative" }}>
          <div style={{ height: "100%", width: `${tier.pct.toFixed(1)}%`, backgroundColor: tier.colorVar, borderRadius: 2 }} />
          {DENSITY_NOTCHES_PCT.map((notchPct, idx) => (
            <span
              key={idx}
              aria-hidden="true"
              data-testid={`density-notch-${idx}`}
              style={{
                position: "absolute",
                top: 0,
                bottom: 0,
                left: `${notchPct.toFixed(1)}%`,
                width: 1,
                backgroundColor: "var(--ttd-lacquer-deep)",
                opacity: 0.75,
              }}
            />
          ))}
        </div>
      </div>

      {/* Player Root ResonanceGauge (authoritative PlaceDetailView.resonance_pct; neutral in Observer) */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid="land-plate-resonance-gauge">
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ color: "var(--ttd-surface-muted)" }}>
            {uiText(lang, "Root Resonance", "Cộng Hưởng Linh Căn", "灵根共鸣")}
          </span>
          {effResonance !== null ? (
            <span data-testid="land-plate-resonance-value" style={{ color: "var(--ttd-jade)", fontVariantNumeric: "tabular-nums", fontWeight: 600 }}>
              {effResonance}%
            </span>
          ) : (
            <span data-testid="land-plate-resonance-observer" style={{ color: "var(--ttd-surface-muted)", fontStyle: "italic" }}>
              {uiText(lang, "— (Observer)", "— (Quan sát)", "—（观世）")}
            </span>
          )}
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 7 }}>
          <div style={{ height: "100%", width: `${effResonance ?? 0}%`, backgroundColor: "var(--ttd-jade)", borderRadius: 2 }} />
        </div>
      </div>

      {/* Hoverable 5-Element ElementSpectrumBar */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }} data-testid="land-plate-element-spectrum">
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-surface-muted)" }}>
          <span>{uiText(lang, "Five-Element Spectrum", "Phổ Ngũ Hành", "五行灵脉分布")}</span>
        </div>
        <div style={{ display: "flex", width: "100%", height: 12, borderRadius: 2, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)" }}>
          {ELEMENTS_SPEC.map((el, idx) => {
            const pct = spectrum[idx] ?? 20;
            const elName = uiText(lang, el.en, el.vi, el.zh);
            const tipProps = createTooltipTriggerProps<HTMLDivElement>({
              entityKey: `ui:land_elem:${place.place_id}:${el.id}`,
              inlineFallback: buildInlineTooltip(
                `ui:land_elem:${place.place_id}:${el.id}`,
                `${elName} (${pct}%)`,
                uiText(lang, `${elName} spiritual affinity at ${place.name}: ${pct}%.`, `Tỉ lệ linh khí hệ ${elName} tại ${place.name}: ${pct}%.`, `${place.name} 的${elName}行灵气占比：${pct}%。`),
              ),
            });
            return (
              <div
                key={el.id}
                tabIndex={0}
                data-testid={`element-spectrum-${el.id}`}
                style={{ width: `${pct}%`, minWidth: 8, backgroundColor: el.colorVar, display: "flex", alignItems: "center", justifyContent: "center", cursor: "help" }}
                {...tipProps}
              />
            );
          })}
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", gap: 4, flexWrap: "wrap", fontSize: 10, color: "var(--ttd-ink-muted)" }}>
          {ELEMENTS_SPEC.map((el, idx) => (
            <span key={el.id} style={{ display: "inline-flex", alignItems: "center", gap: 2 }}>
              <img src={resolveElementIcon(el.id, false)} alt="" width={11} height={11} style={{ objectFit: "contain" }} />
              <span>{uiText(lang, el.en, el.vi, el.zh)} {spectrum[idx] ?? 20}%</span>
            </span>
          ))}
        </div>
      </div>

      {/* Danger 5-diamond pip meter + Residents + Coords */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
        <div style={KPI_BOX_STYLE} data-testid="land-plate-danger-pips">
          <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
            <img src="/assets/icons/ui/prov_access.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Danger", "Nguy hiểm", "危险")}
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
            {Array.from({ length: 5 }, (_, i) => (
              <span
                key={i}
                aria-hidden="true"
                data-testid={`danger-diamond-${i}`}
                data-filled={i < dangerPips ? "true" : "false"}
                style={{
                  width: 8,
                  height: 8,
                  transform: "rotate(45deg)",
                  display: "inline-block",
                  border: "1px solid var(--ttd-sepia-line)",
                  backgroundColor: i < dangerPips
                    ? (dangerHigh ? "var(--ttd-cinnabar-light)" : "var(--ttd-amber-wood)")
                    : "transparent",
                }}
              />
            ))}
            <span style={{ ...KPI_VALUE_STYLE, marginLeft: 3, color: dangerHigh ? "var(--ttd-cinnabar-light)" : "var(--ttd-surface-ink)" }}>
              {formatNum(place.danger, 1, lang)}
            </span>
          </span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Residents", "Tu sĩ tại chỗ", "常驻修士")}</span>
          <span style={KPI_VALUE_STYLE}>{place.resident_count}</span>
        </div>
        <div style={KPI_BOX_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Coords", "Tọa độ", "坐标")}</span>
          <span style={KPI_VALUE_STYLE}>
            {place.tile !== null ? `${place.tile[0]}, ${place.tile[1]}` : "—"}
          </span>
        </div>
      </div>
    </article>
  );
}
