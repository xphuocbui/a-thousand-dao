/**
 * D7 New Game birth appearance preset picker (`docs/specs/living-fighters-v2-spec.md` §5.4).
 * Named exports only so `overlay_registry.ts` skips this subcomponent.
 */

import type { CSSProperties } from "react";
import { playUiCue } from "../../audio/index.js";
import { useActiveWindowTooltipRootKey } from "../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../components/use_tooltip_trigger.js";
import { uiText, type UiLang } from "../components/index.js";

export type FighterPresetId =
  | "tan_tu_m" | "tan_tu_f" | "tong_mon_m" | "tong_mon_f" | "gia_toc_m" | "gia_toc_f";

export interface FighterPresetDef {
  readonly id: FighterPresetId;
  readonly origin: "tan_tu" | "tong_mon" | "gia_toc";
  readonly gender: "male" | "female";
  readonly portraitKey: string;
  readonly portraitUrl: string;
  readonly enShort: string;
  readonly enFull: string;
  readonly viShort: string;
  readonly viFull: string;
  readonly zhShort: string;
  readonly zhFull: string;
}

export const DEFAULT_FIGHTER_PRESET: FighterPresetId = "tong_mon_m";
const DEFAULT_PORTRAIT_KEY = "m_youth_minor_chinh_low_0";

const RAW_PRESETS: ReadonlyArray<readonly [
  FighterPresetId, "tan_tu" | "tong_mon" | "gia_toc", "male" | "female", string,
  string, string, string, string, string, string,
]> = [
  ["tan_tu_m", "tan_tu", "male", "m_youth_loose_low_0", "Rogue (M)", "Rogue · Male", "Tán · Nam", "Tán Tu · Nam", "散修（男）", "散修 · 男"],
  ["tan_tu_f", "tan_tu", "female", "f_youth_loose_low_0", "Rogue (F)", "Rogue · Female", "Tán · Nữ", "Tán Tu · Nữ", "散修（女）", "散修 · 女"],
  ["tong_mon_m", "tong_mon", "male", "m_youth_minor_chinh_low_0", "Sect (M)", "Sect · Male", "Tông · Nam", "Tông Môn · Nam", "宗门（男）", "宗门 · 男"],
  ["tong_mon_f", "tong_mon", "female", "f_youth_minor_chinh_low_0", "Sect (F)", "Sect · Female", "Tông · Nữ", "Tông Môn · Nữ", "宗门（女）", "宗门 · 女"],
  ["gia_toc_m", "gia_toc", "male", "m_youth_minor_trung_low_0", "Clan (M)", "Clan · Male", "Gia · Nam", "Gia Tộc · Nam", "世家（男）", "世家 · 男"],
  ["gia_toc_f", "gia_toc", "female", "f_youth_minor_trung_low_0", "Clan (F)", "Clan · Female", "Gia · Nữ", "Gia Tộc · Nữ", "世家（女）", "世家 · 女"],
];

export const D7_FIGHTER_PRESETS: readonly FighterPresetDef[] = RAW_PRESETS.map(
  ([id, origin, gender, portraitKey, enShort, enFull, viShort, viFull, zhShort, zhFull]) => ({
    id, origin, gender, portraitKey,
    portraitUrl: `/assets/portraits/type/${portraitKey}.webp`,
    enShort, enFull, viShort, viFull, zhShort, zhFull,
  }),
);

const PRESET_BY_ID: ReadonlyMap<string, FighterPresetDef> = new Map(
  D7_FIGHTER_PRESETS.map((p) => [p.id, p]),
);

/** Auto-matches the D7 preset for `(originId, gender)`, falling back to `tong_mon_m`. */
export function autoMatchFighterPreset(
  originId: string | null | undefined,
  gender: string | null | undefined,
): FighterPresetId {
  const cleanOrigin = (originId ?? "").trim().toLowerCase();
  const suffix = (gender ?? "").trim().toLowerCase() === "female" ? "f" : "m";
  const matchedOrigin =
    cleanOrigin === "tan_tu" || cleanOrigin === "tong_mon" || cleanOrigin === "gia_toc"
      ? cleanOrigin : "tong_mon";
  const candidate = `${matchedOrigin}_${suffix}` as FighterPresetId;
  return PRESET_BY_ID.has(candidate) ? candidate : DEFAULT_FIGHTER_PRESET;
}

/** Returns the verified youth portrait stem for a D7 preset (fallback: `m_youth_minor_chinh_low_0`). */
export function portraitKeyForPreset(presetId: string | null | undefined): string {
  return PRESET_BY_ID.get((presetId ?? "").trim().toLowerCase())?.portraitKey ?? DEFAULT_PORTRAIT_KEY;
}

/** Returns the `/assets/portraits/type/<key>.webp` URL for a D7 preset. */
export function portraitUrlForPreset(presetId: string | null | undefined): string {
  return `/assets/portraits/type/${portraitKeyForPreset(presetId)}.webp`;
}

const GRID_STYLE: CSSProperties = { display: "grid", gridTemplateColumns: "repeat(6, minmax(0, 1fr))", gap: 6, width: "100%" };
const LABEL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)",
  fontWeight: 700, color: "var(--ttd-ink-dark)", marginBottom: 4, cursor: "help",
};
const IMG_FRAME_STYLE: CSSProperties = {
  width: "100%", aspectRatio: "1 / 1", borderRadius: 2, overflow: "hidden",
  backgroundColor: "var(--ttd-recess)", border: "1px solid rgba(138, 109, 59, 0.55)",
};
const IMG_STYLE: CSSProperties = { width: "100%", height: "100%", display: "block", objectFit: "cover", objectPosition: "50% 18%" };
const CAPTION_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)", fontWeight: 600, lineHeight: 1.15,
  whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis", padding: "1px 1px 2px",
};

function cardStyle(selected: boolean): CSSProperties {
  return {
    display: "flex", flexDirection: "column", alignItems: "stretch", gap: 3, minWidth: 0, padding: 3,
    borderRadius: 3, cursor: "pointer", textAlign: "center",
    border: selected ? "2px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-brass-line)",
    backgroundColor: selected ? "var(--ttd-lacquer-elevated)" : "var(--ttd-lacquer-bg)",
    boxShadow: selected ? "0 0 0 1px var(--ttd-brass-bright), 0 2px 6px var(--ttd-shadow)" : "0 1px 4px var(--ttd-shadow)",
    color: selected ? "var(--ttd-gold-tab)" : "var(--ttd-gold-text, #e8d9b5)",
  };
}

export interface FighterPresetPickerProps {
  readonly value: FighterPresetId;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSelect: (presetId: FighterPresetId) => void;
}

/** 6-column responsive D7 combat appearance & starting portrait selector. */
export function FighterPresetPicker({ value, busy, lang, onSelect }: FighterPresetPickerProps) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const headerText = uiText(lang, "Fighter appearance", "Dung mạo chiến đấu", "战斗形象");
  const tipText = uiText(
    lang,
    "Choose your cultivator's combat appearance and starting portrait. Auto-matches your Origin and Gender until you pick a custom look.",
    "Chọn dung mạo chiến đấu và chân dung khởi đầu của tu sĩ. Tự động khớp với Xuất thân và Giới tính cho đến khi bạn tự chọn kiểu riêng.",
    "选择修士的斗法形象与初始肖像。在手动自选之前，将随出身与性别自动匹配。",
  );
  const headerTipProps = createTooltipTriggerProps(
    {
      entityKey: "ui:menu:fighter_preset:tip",
      inlineFallback: buildInlineTooltip("ui:menu:fighter_preset:tip", headerText, tipText),
      placement: "top-left",
    },
    activeTipKey,
  );

  return (
    <div data-testid="fighter-preset-picker">
      <div tabIndex={0} style={LABEL_STYLE} {...headerTipProps}>
        <span>{headerText}</span>
        <span aria-hidden="true" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>(?)</span>
      </div>
      <div style={GRID_STYLE} role="group" aria-label={headerText}>
        {D7_FIGHTER_PRESETS.map((preset) => {
          const selected = preset.id === value;
          const shortLabel = uiText(lang, preset.enShort, preset.viShort, preset.zhShort);
          const fullLabel = uiText(lang, preset.enFull, preset.viFull, preset.zhFull);
          return (
            <button
              key={preset.id}
              type="button"
              disabled={busy}
              aria-pressed={selected}
              aria-label={fullLabel}
              style={cardStyle(selected)}
              data-testid={`btn-fighter-preset-${preset.id}`}
              onClick={() => { playUiCue("tab_switch"); onSelect(preset.id); }}
            >
              <div style={IMG_FRAME_STYLE}>
                <img src={preset.portraitUrl} alt={fullLabel} loading="eager" decoding="async" style={IMG_STYLE} />
              </div>
              <span style={CAPTION_STYLE}>{shortLabel}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
