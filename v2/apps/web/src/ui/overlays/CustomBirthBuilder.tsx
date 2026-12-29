/**
 * Self-Made (`tu_dinh`) Custom Birth Builder ported from v1 `game_menu.gd:1734-1860`.
 *
 * Exposes:
 * - `-5/-1/+1/+5` controls for all 6 Talents (`ngo_tinh`, `can_cot`, `than_hon`, `khi_van`, `dao_tam`, `mi_luc`)
 * - Per-element toggles (min 1 active) with `10..100` purity steppers (`-10/-1/+1/+10`)
 * - 8 Variant Root toggles (`phong`, `huyet`, `hu_khong`, `loi`, `am`, `hon_don`, `quang`, `bang`) with live qualification tooltips.
 *
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import { playUiCue } from "../../audio/index.js";
import { resolveElementIcon, uiText, type UiLang } from "../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export type CustomTalentId = "ngo_tinh" | "can_cot" | "than_hon" | "khi_van" | "dao_tam" | "mi_luc";
export type CustomElementId = "moc" | "hoa" | "tho" | "kim" | "thuy";
export type CustomVariantId = "phong" | "huyet" | "hu_khong" | "loi" | "am" | "hon_don" | "quang" | "bang";

export interface CustomBirthSpec {
  readonly talents: Readonly<Record<CustomTalentId, number>>;
  readonly purities: Readonly<Partial<Record<CustomElementId, number>>>;
  readonly variants: readonly CustomVariantId[];
}

export const CUSTOM_TALENT_SPECS: readonly {
  readonly id: CustomTalentId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}[] = [
  { id: "ngo_tinh", en: "Comprehension", vi: "Ngộ Tính", zh: "悟性" },
  { id: "can_cot", en: "Constitution", vi: "Căn Cốt", zh: "根骨" },
  { id: "than_hon", en: "Divine Soul", vi: "Thần Hồn", zh: "神魂" },
  { id: "khi_van", en: "Fortune", vi: "Khí Vận", zh: "气运" },
  { id: "dao_tam", en: "Dao Heart", vi: "Đạo Tâm", zh: "道心" },
  { id: "mi_luc", en: "Charisma", vi: "Mị Lực", zh: "魅力" },
];

export const CUSTOM_ELEMENT_SPECS: readonly {
  readonly id: CustomElementId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}[] = [
  { id: "moc", en: "Wood", vi: "Mộc", zh: "木" },
  { id: "hoa", en: "Fire", vi: "Hỏa", zh: "火" },
  { id: "tho", en: "Earth", vi: "Thổ", zh: "土" },
  { id: "kim", en: "Metal", vi: "Kim", zh: "金" },
  { id: "thuy", en: "Water", vi: "Thủy", zh: "水" },
];

export const CUSTOM_VARIANT_SPECS: readonly {
  readonly id: CustomVariantId;
  readonly origin: "innate" | "convergence" | "transmutation";
  readonly requires: readonly CustomElementId[];
  readonly maxElements?: number;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}[] = [
  { id: "phong", origin: "innate", requires: [], en: "Wind", vi: "Phong", zh: "风" },
  { id: "huyet", origin: "innate", requires: [], en: "Blood", vi: "Huyết", zh: "血" },
  { id: "hu_khong", origin: "innate", requires: [], maxElements: 2, en: "Void", vi: "Hư Không", zh: "虚空" },
  { id: "loi", origin: "convergence", requires: ["hoa", "kim"], en: "Lightning", vi: "Lôi", zh: "雷" },
  { id: "am", origin: "convergence", requires: ["tho", "thuy"], en: "Yin / Shadow", vi: "Âm", zh: "暗" },
  { id: "hon_don", origin: "convergence", requires: ["moc", "hoa", "tho", "kim", "thuy"], en: "Chaos", vi: "Hỗn Độn", zh: "混沌" },
  { id: "quang", origin: "transmutation", requires: ["hoa"], en: "Light", vi: "Quang", zh: "光" },
  { id: "bang", origin: "transmutation", requires: ["thuy"], en: "Ice", vi: "Băng", zh: "冰" },
];

export function createDefaultCustomBirth(): CustomBirthSpec {
  return {
    talents: { ngo_tinh: 45, can_cot: 45, than_hon: 45, khi_van: 45, dao_tam: 45, mi_luc: 45 },
    purities: { moc: 50, thuy: 50 },
    variants: [],
  };
}

/** Evaluates v1 qualification rules for each of the 8 Variant Roots (`game_menu.gd:113-122`). */
export function customVariantQualifies(
  variantId: CustomVariantId,
  purities: Readonly<Partial<Record<CustomElementId, number>>>,
): boolean {
  const spec = CUSTOM_VARIANT_SPECS.find((v) => v.id === variantId);
  if (spec === undefined) return false;
  const activeElems = Object.keys(purities) as CustomElementId[];
  if (spec.maxElements !== undefined && activeElems.length > spec.maxElements) return false;
  return spec.requires.every((req) => purities[req] !== undefined);
}

export interface CustomBirthBuilderProps {
  readonly value: CustomBirthSpec;
  readonly busy: boolean;
  readonly cbMode: boolean;
  readonly lang: UiLang;
  readonly onChange: (next: CustomBirthSpec) => void;
}

/** Recessed parchment panel exposing all 6 Talents, 5 Element purities, and 8 Variant Roots. */
export function CustomBirthBuilder({ value, busy, cbMode, lang, onChange }: CustomBirthBuilderProps) {
  const activeElemCount = Object.keys(value.purities).length;

  const setTalent = (id: CustomTalentId, nextVal: number): void => {
    const clamped = Math.max(1, Math.min(100, Math.trunc(nextVal)));
    onChange({ ...value, talents: { ...value.talents, [id]: clamped } });
  };

  const toggleElement = (id: CustomElementId): void => {
    const has = value.purities[id] !== undefined;
    if (has && activeElemCount <= 1) return;
    const nextPurities: Partial<Record<CustomElementId, number>> = { ...value.purities };
    if (has) delete nextPurities[id];
    else nextPurities[id] = 50;
    const prunedVariants = value.variants.filter((v) => customVariantQualifies(v, nextPurities));
    playUiCue("tab_switch");
    onChange({ ...value, purities: nextPurities, variants: prunedVariants });
  };

  const stepPurity = (id: CustomElementId, delta: number): void => {
    const cur = value.purities[id] ?? 50;
    const clamped = Math.max(10, Math.min(100, cur + delta));
    onChange({ ...value, purities: { ...value.purities, [id]: clamped } });
  };

  const toggleVariant = (id: CustomVariantId): void => {
    if (!customVariantQualifies(id, value.purities)) return;
    const has = value.variants.includes(id);
    const nextVariants = has ? value.variants.filter((v) => v !== id) : [...value.variants, id];
    playUiCue("tab_switch");
    onChange({ ...value, variants: nextVariants });
  };

  return (
    <div
      data-testid="custom-birth-builder"
      style={{
        display: "flex", flexDirection: "column", gap: 8, padding: 8, borderRadius: 3,
        border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-parchment-well)",
      }}
    >
      <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
        {uiText(lang, "Self-Made Character Builder (Tự Định)", "Tự Định Nhân Vật (Thiên Phú & Linh Căn)", "自定降生（六维天赋与灵根）")}
      </strong>

      {/* 6 Talents */}
      <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="custom-birth-talents">
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Six Innate Talents (1–100)", "Lục Đại Thiên Phú (1–100)", "六维天赋（1–100）")}
        </span>
        {CUSTOM_TALENT_SPECS.map((t) => {
          const cur = value.talents[t.id];
          return (
            <div key={t.id} style={{ display: "flex", alignItems: "center", gap: 4 }} data-testid={`custom-talent-${t.id}`}>
              <img src={`/assets/icons/ui/tp_${t.id}.png`} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span style={{ flex: 1, fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-ink-dark)" }}>
                {uiText(lang, t.en, t.vi, t.zh)}
              </span>
              {([-5, -1] as const).map((d) => (
                <button key={d} type="button" className="ttd-wood-btn" style={{ minWidth: "calc(28px * var(--ttd-ui-scale, 1))", padding: "1px 4px", fontSize: "var(--ttd-text-xs)" }} disabled={busy || cur <= 1} data-testid={`btn-talent-${t.id}-${d === -5 ? "m5" : "m1"}`} onClick={() => setTalent(t.id, cur + d)}>
                  {d === -5 ? "−5" : "−1"}
                </button>
              ))}
              <strong style={{ minWidth: "calc(28px * var(--ttd-ui-scale, 1))", textAlign: "center", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }} data-testid={`val-talent-${t.id}`}>
                {cur}
              </strong>
              {([1, 5] as const).map((d) => (
                <button key={d} type="button" className="ttd-wood-btn" style={{ minWidth: "calc(28px * var(--ttd-ui-scale, 1))", padding: "1px 4px", fontSize: "var(--ttd-text-xs)" }} disabled={busy || cur >= 100} data-testid={`btn-talent-${t.id}-${d === 5 ? "p5" : "p1"}`} onClick={() => setTalent(t.id, cur + d)}>
                  {d === 5 ? "+5" : "+1"}
                </button>
              ))}
            </div>
          );
        })}
      </div>

      {/* 5 Elements + 10..100 Purity Steppers */}
      <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="custom-birth-elements">
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Base Elements & Purity (10–100)", "Ngũ Hành Linh Căn & Độ Tinh Khiết (10–100)", "基础五行灵根与纯度（10–100）")}
        </span>
        {CUSTOM_ELEMENT_SPECS.map((el) => {
          const active = value.purities[el.id] !== undefined;
          const purity = value.purities[el.id] ?? 50;
          const isLast = active && activeElemCount <= 1;
          return (
            <div key={el.id} style={{ display: "flex", alignItems: "center", gap: 4 }} data-testid={`custom-elem-${el.id}`}>
              <button
                type="button"
                className={`ttd-wood-btn ${active ? "ttd-btn-commit" : ""}`}
                style={{ flex: 1, justifyContent: "flex-start", gap: 5, fontSize: "var(--ttd-text-xs)" }}
                disabled={busy || isLast}
                aria-pressed={active}
                data-testid={`btn-elem-toggle-${el.id}`}
                onClick={() => toggleElement(el.id)}
              >
                <img src={resolveElementIcon(el.id, cbMode)} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                <span>{active ? "✓ " : ""}{uiText(lang, el.en, el.vi, el.zh)}</span>
              </button>
              {active && (
                <>
                  {([-10, -1] as const).map((d) => (
                    <button key={d} type="button" className="ttd-wood-btn" style={{ minWidth: "calc(30px * var(--ttd-ui-scale, 1))", padding: "1px 4px", fontSize: "var(--ttd-text-xs)" }} disabled={busy || purity <= 10} data-testid={`btn-elem-${el.id}-${d === -10 ? "m10" : "m1"}`} onClick={() => stepPurity(el.id, d)}>
                      {d === -10 ? "−10" : "−1"}
                    </button>
                  ))}
                  <strong style={{ minWidth: "calc(28px * var(--ttd-ui-scale, 1))", textAlign: "center", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }} data-testid={`val-elem-${el.id}`}>
                    {purity}
                  </strong>
                  {([1, 10] as const).map((d) => (
                    <button key={d} type="button" className="ttd-wood-btn" style={{ minWidth: "calc(30px * var(--ttd-ui-scale, 1))", padding: "1px 4px", fontSize: "var(--ttd-text-xs)" }} disabled={busy || purity >= 100} data-testid={`btn-elem-${el.id}-${d === 10 ? "p10" : "p1"}`} onClick={() => stepPurity(el.id, d)}>
                      {d === 10 ? "+10" : "+1"}
                    </button>
                  ))}
                </>
              )}
            </div>
          );
        })}
      </div>

      {/* 8 Variant Roots */}
      <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="custom-birth-variants">
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Variant Spiritual Roots (8)", "Dị Linh Căn (8 loại)", "异灵根（8种）")}
        </span>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          {CUSTOM_VARIANT_SPECS.map((v) => {
            const qual = customVariantQualifies(v.id, value.purities);
            const picked = qual && value.variants.includes(v.id);
            const reqText =
              v.maxElements !== undefined
                ? uiText(lang, `Requires at most ${v.maxElements} base elements.`, `Yêu cầu tối đa ${v.maxElements} hành cơ bản.`, `要求基础灵根不超过 ${v.maxElements} 种。`)
                : v.requires.length > 0
                  ? uiText(lang, `Requires: ${v.requires.join(" + ")}`, `Yêu cầu: ${v.requires.join(" + ")}`, `需要五行：${v.requires.join(" + ")}`)
                  : uiText(lang, "Innate variant root — no element prerequisites.", "Dị linh căn tiên thiên — không đòi hỏi ngũ hành.", "先天异灵根，无五行前置要求。");
            const vName = uiText(lang, v.en, v.vi, v.zh);
            const tipProps = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:custom_variant:${v.id}`,
              inlineFallback: buildInlineTooltip(`ui:custom_variant:${v.id}`, vName, reqText),
            });
            return (
              <button
                key={v.id}
                type="button"
                aria-pressed={picked}
                disabled={busy || !qual}
                className={`ttd-wood-btn ${picked ? "ttd-btn-commit" : ""}`}
                style={{ fontSize: "var(--ttd-text-xs)", padding: "3px 8px", opacity: qual ? 1 : 0.55 }}
                data-testid={`btn-variant-${v.id}`}
                onClick={() => toggleVariant(v.id)}
                {...tipProps}
              >
                <img src={resolveElementIcon(v.id, cbMode)} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                <span>{picked ? "✓ " : ""}{vName}</span>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
}
