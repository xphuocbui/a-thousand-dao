/**
 * Interactive Rebirth Flow panel matching v1 `succession_screen.gd:1192-1655`.
 *
 * Includes: Name input, Male/Female toggle, Fated (`thien_dinh`) vs Self-Made (`tu_dinh`)
 * birth mode with 6 Thiên Phú stat steppers (`±1`/`±5`), 5 Element toggles & purity steppers
 * (`±1`/`±10`), 8 Variant Root toggles, selectable free origins (`tan_tu`, `tong_mon`, `gia_toc`),
 * and paid Sect/Clan lineage rebirth cards.
 */

import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { UncontrolledTextInput } from "../../input/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  CUSTOM_ELEMENT_IDS,
  CUSTOM_THIEN_PHU_IDS,
  CUSTOM_VARIANTS,
  DEFAULT_LINEAGE_KARMA_COST,
  REBIRTH_ORIGINS,
  clampCustomPurity,
  clampCustomStat,
  qualifiesCustomVariant,
  type CustomElementId,
  type CustomThienPhuId,
  type CustomVariantDef,
  type ExtendedSuccessionView,
} from "./succession_logic.js";
import type { RebirthConfigState, RebirthSelectionKind } from "./succession_selection.js";

export { createInitialRebirthConfig, type RebirthConfigState, type RebirthSelectionKind } from "./succession_selection.js";

const STAT_LABELS: Readonly<Record<CustomThienPhuId, readonly [string, string, string]>> = {
  ngo_tinh: ["Comprehension", "Ngộ Tính", "悟性"],
  can_cot: ["Root Bone", "Căn Cốt", "根骨"],
  than_hon: ["Spirit Soul", "Thần Hồn", "神魂"],
  khi_van: ["Fortune", "Khí Vận", "气运"],
  dao_tam: ["Dao Heart", "Đạo Tâm", "道心"],
  mi_luc: ["Charisma", "Mị Lực", "魅力"],
};

const ELEM_LABELS: Readonly<Record<CustomElementId, readonly [string, string, string]>> = {
  kim: ["Metal", "Kim", "金"],
  moc: ["Wood", "Mộc", "木"],
  thuy: ["Water", "Thủy", "水"],
  hoa: ["Fire", "Hỏa", "火"],
  tho: ["Earth", "Thổ", "土"],
};

const VARIANT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  phong: ["Wind", "Phong", "风"],
  huyet: ["Blood", "Huyết", "血"],
  hu_khong: ["Void", "Hư Không", "虚空"],
  loi: ["Thunder", "Lôi", "雷"],
  am: ["Dark", "Ám", "暗"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"],
  quang: ["Light", "Quang", "光"],
  bang: ["Ice", "Băng", "冰"],
};

export interface SuccessionRebirthPanelProps {
  readonly data: ExtendedSuccessionView;
  readonly config: RebirthConfigState;
  readonly karmaTotal: number;
  readonly disabled: boolean;
  readonly lang: UiLang;
  readonly onChange: (next: RebirthConfigState) => void;
  readonly onSelectRebirth: (kind: RebirthSelectionKind, originId: string) => void;
}

/** What a variant root needs, for its tooltip. */
export function variantRequirementText(vd: CustomVariantDef, lang: UiLang): string {
  if (vd.maxElements === 1) {
    return uiText(lang, "Requires a single base element (Single Root).", "Yêu cầu chỉ có 1 ngũ hành (Thiên Linh Căn).", "需单系天灵根。");
  }
  if (vd.maxElements !== undefined) {
    return uiText(lang, `Requires at most ${vd.maxElements} base elements.`, `Yêu cầu tối đa ${vd.maxElements} ngũ hành.`, `最多选择 ${vd.maxElements} 种基础灵根。`);
  }
  if (vd.requires.length > 0) {
    const roots = vd.requires.join(" + ");
    return uiText(lang, `Requires: ${roots}`, `Yêu cầu: ${roots}`, `需要：${roots}`);
  }
  return uiText(lang, "Innate variant root.", "Dị linh căn bẩm sinh.", "先天变异灵根。");
}

/** Interactive Rebirth Flow panel (Origins, Paid Lineages, Name/Gender, Fated vs Self-Made custom builder). */
export function SuccessionRebirthPanel({
  data,
  config,
  karmaTotal,
  disabled,
  lang,
  onChange,
  onSelectRebirth,
}: SuccessionRebirthPanelProps) {
  const activeElems = new Set<CustomElementId>(
    CUSTOM_ELEMENT_IDS.filter((eid) => config.purities[eid] !== undefined),
  );
  const lin = data.lineage;
  const linCost = lin?.cost ?? DEFAULT_LINEAGE_KARMA_COST;
  const linAfford = karmaTotal >= linCost;
  const sectAlive = Boolean(lin?.sect_alive && lin?.sect_id);
  const clanAvail = Boolean(lin?.clan_available);

  const fatedTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:succession:birth-mode:thien_dinh",
    inlineFallback: buildInlineTooltip(
      "ui:succession:birth-mode:thien_dinh",
      uiText(lang, "Fated (Thiên Định)", "Thiên Định", "天定"),
      uiText(
        lang,
        "Records to the Codex and earns Karma. Opens with one Destiny choice (pick 1 of 3); Karma buys more.",
        "Ghi vào Điển Tịch và tích lũy Nghiệp lực. Khai mở một lượt Thiên Mệnh (chọn 1 trong 3); dùng Nghiệp mua thêm.",
        "计入典籍并可获业力。开局一次天命抉择（三选一），可用业力加购。",
      ),
    ),
  });
  const selfMadeTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:succession:birth-mode:tu_dinh",
    inlineFallback: buildInlineTooltip(
      "ui:succession:birth-mode:tu_dinh",
      uiText(lang, "Self-Made (Tự Định)", "Tự Định", "自定"),
      uiText(
        lang,
        "Customize all 6 Thiên Phú stats, base elements/purities, and variant roots. Earns 0 Karma, writes no Codex progress, and cannot buy extra Destiny choices.",
        "Tự chỉnh 6 chỉ số Thiên Phú, ngũ hành linh căn và dị linh căn. Không tích Nghiệp lực, không ghi Điển Tịch, không mua thêm lượt Thiên Mệnh.",
        "自定六维天赋、五行灵根与变异灵根。不计业力、不录典籍，亦不可加购天命抉择。",
      ),
    ),
  });

  const setStat = (sid: CustomThienPhuId, nextVal: number): void => {
    onChange({ ...config, stats: { ...config.stats, [sid]: clampCustomStat(nextVal) } });
  };

  const toggleElem = (eid: CustomElementId): void => {
    const has = config.purities[eid] !== undefined;
    if (has && activeElems.size <= 1) return;
    const nextPurities: Partial<Record<CustomElementId, number>> = { ...config.purities };
    if (has) {
      delete nextPurities[eid];
    } else {
      nextPurities[eid] = 60;
    }
    const nextActive = new Set<CustomElementId>(
      CUSTOM_ELEMENT_IDS.filter((id) => nextPurities[id] !== undefined),
    );
    const prunedVariants = config.variants.filter((vid) => {
      const def = CUSTOM_VARIANTS.find((v) => v.id === vid);
      return def !== undefined && qualifiesCustomVariant(def, nextActive);
    });
    onChange({ ...config, purities: nextPurities, variants: prunedVariants });
  };

  const setPurity = (eid: CustomElementId, nextVal: number): void => {
    onChange({ ...config, purities: { ...config.purities, [eid]: clampCustomPurity(nextVal) } });
  };

  const toggleVariant = (vid: string): void => {
    const has = config.variants.includes(vid);
    onChange({
      ...config,
      variants: has ? config.variants.filter((v) => v !== vid) : [...config.variants, vid],
    });
  };

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}
      data-testid="succession-rebirth-panel"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
          {uiText(lang, "REBIRTH — +16 YEARS", "LUÂN HỒI — +16 NĂM", "轮回转世 — +16年")}
        </strong>
        <span style={PILL_BADGE_STYLE}>
          {config.birthMode === "thien_dinh"
            ? uiText(lang, "Fated", "Thiên Định", "天定")
            : uiText(lang, "Self-Made", "Tự Định", "自定")}
        </span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      {/* Name + Gender row */}
      <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
        <UncontrolledTextInput
          className="ttd-input"
          syncValue={config.name}
          disabled={disabled}
          data-testid="input-rebirth-name"
          placeholder={uiText(lang, "Successor name...", "Tên hậu nhân chuyển thế...", "转世道号...")}
          style={{ flex: 1, minWidth: 160 }}
          onRawInput={(name) => onChange({ ...config, name })}
        />
        {(["male", "female"] as const).map((g) => (
          <button
            key={g}
            type="button"
            disabled={disabled}
            data-testid={`btn-rebirth-gender-${g}`}
            className={`ttd-v1-tab ${config.gender === g ? "ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 28, padding: "2px 10px", fontSize: "var(--ttd-text-xs)" }}
            onClick={() => onChange({ ...config, gender: g })}
          >
            {g === "male" ? uiText(lang, "Male", "Nam", "男") : uiText(lang, "Female", "Nữ", "女")}
          </button>
        ))}
      </div>

      {/* Birth mode toggle */}
      <div style={{ ...FILTER_ROW_STYLE, alignItems: "center" }}>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
          {uiText(lang, "Birth Mode:", "Mệnh Cách:", "命格模式：")}
        </span>
        <button
          type="button"
          disabled={disabled}
          data-testid="btn-rebirth-mode-thien_dinh"
          className={`ttd-v1-tab ${config.birthMode === "thien_dinh" ? "ttd-v1-tab-active" : ""}`}
          style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => onChange({ ...config, birthMode: "thien_dinh" })}
          {...fatedTip}
        >
          {uiText(lang, "Fated (Thiên Định)", "Thiên Định", "天定")}
        </button>
        <button
          type="button"
          disabled={disabled}
          data-testid="btn-rebirth-mode-tu_dinh"
          className={`ttd-v1-tab ${config.birthMode === "tu_dinh" ? "ttd-v1-tab-active" : ""}`}
          style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => onChange({ ...config, birthMode: "tu_dinh" })}
          {...selfMadeTip}
        >
          {uiText(lang, "Self-Made (Tự Định)", "Tự Định", "自定")}
        </button>
      </div>

      {/* Self-Made Custom Birth Builder */}
      {config.birthMode === "tu_dinh" && (
        <div
          data-testid="succession-custom-birth-panel"
          style={{
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-parchment-recess)",
            display: "flex",
            flexDirection: "column",
            gap: 8,
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Thiên Phú Stats (1–100)", "Chỉ Số Thiên Phú (1–100)", "六维天赋（1–100）")}
          </strong>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(196px, 1fr))", rowGap: 4, columnGap: 14 }}>
            {CUSTOM_THIEN_PHU_IDS.map((sid) => {
              const cur = config.stats[sid];
              const [en, vi, zh] = STAT_LABELS[sid];
              return (
                <div key={sid} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4 }}>
                  <span>{uiText(lang, en, vi, zh)}</span>
                  <div style={{ display: "inline-flex", alignItems: "center", gap: 1 }}>
                    <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || cur <= 1} data-testid={`btn-stat-${sid}-m5`} onClick={() => setStat(sid, cur - 5)}>−5</button>
                    <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || cur <= 1} data-testid={`btn-stat-${sid}-m1`} onClick={() => setStat(sid, cur - 1)}>−</button>
                    <strong data-testid={`val-stat-${sid}`} style={{ minWidth: 24, textAlign: "center" }}>{cur}</strong>
                    <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || cur >= 100} data-testid={`btn-stat-${sid}-p1`} onClick={() => setStat(sid, cur + 1)}>+</button>
                    <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || cur >= 100} data-testid={`btn-stat-${sid}-p5`} onClick={() => setStat(sid, cur + 5)}>+5</button>
                  </div>
                </div>
              );
            })}
          </div>

          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Spiritual Roots & Purity (10–100)", "Linh Căn & Độ Thuần (10–100)", "灵根与纯度（10–100）")}
          </strong>
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {CUSTOM_ELEMENT_IDS.map((eid) => {
              const has = config.purities[eid] !== undefined;
              const pur = config.purities[eid] ?? 60;
              const [en, vi, zh] = ELEM_LABELS[eid];
              const lastElem = has && activeElems.size <= 1;
              return (
                <div key={eid} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                  <button
                    type="button"
                    disabled={disabled || lastElem}
                    data-testid={`btn-elem-toggle-${eid}`}
                    className={`ttd-v1-tab ${has ? "ttd-v1-tab-active" : ""}`}
                    style={{ minWidth: 88, minHeight: 24, padding: "1px 8px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => toggleElem(eid)}
                  >
                    {uiText(lang, en, vi, zh)}
                  </button>
                  {has ? (
                    <div style={{ display: "inline-flex", alignItems: "center", gap: 2 }}>
                      <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || pur <= 10} data-testid={`btn-elem-${eid}-m10`} onClick={() => setPurity(eid, pur - 10)}>−10</button>
                      <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || pur <= 10} data-testid={`btn-elem-${eid}-m1`} onClick={() => setPurity(eid, pur - 1)}>−</button>
                      <strong data-testid={`val-elem-${eid}`} style={{ minWidth: 26, textAlign: "center" }}>{pur}</strong>
                      <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || pur >= 100} data-testid={`btn-elem-${eid}-p1`} onClick={() => setPurity(eid, pur + 1)}>+</button>
                      <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px" }} disabled={disabled || pur >= 100} data-testid={`btn-elem-${eid}-p10`} onClick={() => setPurity(eid, pur + 10)}>+10</button>
                    </div>
                  ) : (
                    <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Inactive", "Chưa chọn", "未选")}</span>
                  )}
                </div>
              );
            })}
          </div>

          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Variant Roots", "Dị Linh Căn", "变异灵根")}
          </strong>
          <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
            {CUSTOM_VARIANTS.map((vd) => {
              const qual = qualifiesCustomVariant(vd, activeElems);
              const picked = qual && config.variants.includes(vd.id);
              const [en, vi, zh] = VARIANT_LABELS[vd.id] ?? [vd.id, vd.id, vd.id];
              const vTip = createTooltipTriggerProps<HTMLButtonElement>({
                entityKey: `ui:succession:variant:${vd.id}`,
                inlineFallback: buildInlineTooltip(`ui:succession:variant:${vd.id}`, uiText(lang, en, vi, zh), variantRequirementText(vd, lang)),
              });
              return (
                <button
                  key={vd.id}
                  type="button"
                  disabled={disabled || !qual}
                  data-testid={`btn-variant-${vd.id}`}
                  className={`ttd-v1-tab ${picked ? "ttd-v1-tab-active" : ""}`}
                  style={{ minHeight: 24, padding: "1px 8px", fontSize: "var(--ttd-text-xs)", opacity: qual ? 1 : 0.5 }}
                  onClick={() => toggleVariant(vd.id)}
                  {...vTip}
                >
                  {uiText(lang, en, vi, zh)}
                </button>
              );
            })}
          </div>
        </div>
      )}

      {/* Selectable Free Origins */}
      <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-ink-muted)" }}>
        {uiText(lang, "Ordinary Origins (Free · 0 Karma)", "Xuất Thân Phổ Thông (Miễn Phí · 0 Nghiệp)", "凡俗出身（免费 · 0 业力）")}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(120px, 1fr))", gap: 6 }}>
        {REBIRTH_ORIGINS.map((orig) => {
          const isSel = config.selectionKind === "rebirth_origin" && config.originId === orig.id;
          return (
            <button
              key={orig.id}
              type="button"
              disabled={disabled}
              aria-pressed={isSel}
              data-testid={`btn-rebirth-origin-${orig.id}`}
              onClick={() => onSelectRebirth("rebirth_origin", orig.id)}
              style={{
                padding: "6px 8px",
                borderRadius: 2,
                border: `${isSel ? 2 : 1}px solid ${isSel ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                backgroundColor: isSel ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                color: "var(--ttd-ink-dark)",
                textAlign: "left",
            fontFamily: "inherit",
                cursor: "pointer",
                display: "flex",
                flexDirection: "column",
                gap: 3,
              }}
            >
              <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, orig.en, orig.vi, orig.zh)}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)" }}>
                {isSel ? uiText(lang, "✓ Selected · Free", "✓ Đã Chọn · 0 Nghiệp", "✓ 已选 · 免费") : uiText(lang, "Free · 0 Karma", "Miễn phí · 0 Nghiệp", "免费 · 0 业力")}
              </span>
            </button>
          );
        })}
      </div>

      {/* Paid Lineages: rendered only when the view offers them */}
      {lin !== undefined && lin !== null && (
      <>
      <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-ink-muted)" }}>
        {uiText(lang, `Paid Lineage Rebirth (${linCost} Karma)`, `Chuyển Thế Kế Mạch (${linCost} Nghiệp)`, `传承转世（${linCost} 业力）`)}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 6 }}>
        <button
          type="button"
          disabled={disabled || !sectAlive || !linAfford}
          data-testid="btn-rebirth-lineage-sect"
          onClick={() => onSelectRebirth("rebirth_lineage_sect", lin?.sect_id ?? "sect")}
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: `${config.selectionKind === "rebirth_lineage_sect" ? 2 : 1}px solid ${
              config.selectionKind === "rebirth_lineage_sect" ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"
            }`,
            backgroundColor: config.selectionKind === "rebirth_lineage_sect" ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
            color: "var(--ttd-ink-dark)",
            textAlign: "left",
            fontFamily: "inherit",
            opacity: sectAlive && linAfford ? 1 : 0.6,
            cursor: sectAlive && linAfford ? "pointer" : "not-allowed",
            display: "flex",
            flexDirection: "column",
            gap: 2,
          }}
        >
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Sect Lineage (${lin?.sect_name || "Predecessor's Sect"})`, `Mạch Tông Môn (${lin?.sect_name || "Tông Cũ"})`, `宗门续脉（${lin?.sect_name || "前世宗门"}）`)}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: sectAlive ? "var(--ttd-jade)" : "var(--ttd-cinnabar)" }}>
            {sectAlive ? uiText(lang, `Active · ${linCost} Karma`, `Còn tồn tại · ${linCost} Nghiệp`, `存续 · ${linCost} 业力`) : uiText(lang, "No active sect", "Không có tông môn", "无存续宗门")}
          </span>
        </button>

        <button
          type="button"
          disabled={disabled || !clanAvail || !linAfford}
          data-testid="btn-rebirth-lineage-clan"
          onClick={() => onSelectRebirth("rebirth_lineage_clan", lin?.clan_surname ?? "clan")}
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: `${config.selectionKind === "rebirth_lineage_clan" ? 2 : 1}px solid ${
              config.selectionKind === "rebirth_lineage_clan" ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"
            }`,
            backgroundColor: config.selectionKind === "rebirth_lineage_clan" ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
            color: "var(--ttd-ink-dark)",
            textAlign: "left",
            fontFamily: "inherit",
            opacity: clanAvail && linAfford ? 1 : 0.6,
            cursor: clanAvail && linAfford ? "pointer" : "not-allowed",
            display: "flex",
            flexDirection: "column",
            gap: 2,
          }}
        >
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Clan Lineage (${lin?.clan_surname || "Predecessor's Clan"})`, `Mạch Gia Tộc (${lin?.clan_surname || "Gia Tộc Cũ"})`, `世家续脉（${lin?.clan_surname || "前世家族"}）`)}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: clanAvail ? "var(--ttd-jade)" : "var(--ttd-cinnabar)" }}>
            {clanAvail ? uiText(lang, `Available · ${linCost} Karma`, `Khả dụng · ${linCost} Nghiệp`, `可用 · ${linCost} 业力`) : uiText(lang, "Clan unavailable", "Không có gia tộc", "家族不可用")}
          </span>
        </button>
      </div>
      </>
      )}
    </section>
  );
}
