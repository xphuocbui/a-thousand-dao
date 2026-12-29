/**
 * v1 `Sculpt` tab for `GodModeDrawer.tsx` (`V19` GM-02, GM-04, Wave 25E Parity).
 *
 * - Dark-wood `Target Cultivator` portrait card (`Pick`, `Pick on Map`, `Sync Open Sheet`, `Open Sheet`)
 * - Spirit Stones accordion: `1k/10k/100k/1M` presets, numeric `SpinBox`, live BOTH `Grant` & `Drain` previews
 * - Interactive `opFlag` toggle (`advance_realm` allow downgrade, `edit_trait` add vs remove)
 * - Collapsible rosewood `<details>` accordions for Items, Cultivation & Realm, Body/Lifespan/Traits/Tribulation
 */

import type { CSSProperties } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  formatLt,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  useWindowQuery,
  type UiLang,
} from "../components/index.js";
import type { GodOpDef } from "./god_mode_catalog.js";
import { GodModeOpFlagToggle } from "./god_mode_seeds_section.js";
import type { GodMapPickMode } from "./god_mode_state_store.js";

const STONE_PRESETS = [
  { label: "1k", value: 1_000 },
  { label: "10k", value: 10_000 },
  { label: "100k", value: 100_000 },
  { label: "1M", value: 1_000_000 },
] as const;

const SUMMARY_STYLE: CSSProperties = {
  padding: "6px 8px",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  cursor: "pointer",
  listStyle: "none",
  borderBottom: "1px solid var(--ttd-brass-line)",
};

const ACCORDION_STYLE: CSSProperties = {
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
  overflow: "hidden",
};

export interface GodModeSculptTabProps {
  readonly lang: UiLang;
  readonly targetId: string;
  readonly amountText: string;
  readonly ops: readonly GodOpDef[];
  readonly selectedOpId: string;
  readonly opFlag: boolean;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly onSelectOp: (op: GodOpDef) => void;
  readonly onChangeOpFlag: (next: boolean) => void;
  readonly onSetAmount: (val: string) => void;
  readonly onExecuteOp: (op: GodOpDef) => void;
  readonly onPickTarget: () => void;
  readonly onPickOnMap: (mode: GodMapPickMode, field: string) => void;
  readonly onSyncOpenSheet: () => void;
  readonly onPickSecondary?: () => void;
}

/** Dark-wood Target portrait card + v1 rosewood collapsible Sculpt accordions. */
export function GodModeSculptTab({
  lang,
  targetId,
  amountText,
  ops,
  selectedOpId,
  opFlag,
  busyCmd,
  sandboxOn,
  onSelectOp,
  onChangeOpFlag,
  onSetAmount,
  onExecuteOp,
  onPickTarget,
  onPickOnMap,
  onSyncOpenSheet,
  onPickSecondary,
}: GodModeSculptTabProps) {
  const isPersonTarget = /^p\d+$/i.test(targetId.trim());
  const charQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `god_sculpt_char:${isPersonTarget ? targetId.trim() : "none"}`,
    { kind: "character_detail", person_id: isPersonTarget ? targetId.trim() : null },
    isPersonTarget,
  );
  const char = isPersonTarget ? charQuery.data : null;

  const parsedAmt = Number.parseFloat(amountText.trim());
  const deltaAmt = Number.isFinite(parsedAmt) ? Math.min(1_000_000, Math.abs(Math.round(parsedAmt))) : 1000;
  const grantOp = ops.find((o) => o.op === "grant_stones");
  const drainOp = ops.find((o) => o.op === "drain_stones");
  const itemOps = ops.filter((o) => o.op === "spawn_item" || o.op === "transfer_artifact");
  const cultOps = ops.filter((o) => o.op === "advance_realm" || o.op === "grant_technique");
  const bodyOps = ops.filter(
    (o) =>
      o.op === "restore_vitality" ||
      o.op === "adjust_lifespan" ||
      o.op === "edit_trait" ||
      o.op === "trigger_tribulation",
  );
  const selectedOp = ops.find((o) => o.op === selectedOpId) ?? ops[0];

  const portraitUrl =
    char !== null
      ? resolvePortraitUrl({
          person_id: char.person_id,
          name: char.name,
          age: char.age,
          realm_index: char.realm_index,
          sect_id: char.sect_id,
          sect_name: char.sect_name,
          sex: char.sex ?? null,
          portrait_path: char.portrait_path ?? null,
        })
      : "/assets/icons/ui/win_character.png";

  const renderOpButton = (item: GodOpDef) => {
    const active = selectedOpId === item.op;
    return (
      <div key={item.op} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <button
          type="button"
          disabled={busyCmd}
          data-testid={`god-op-${item.op}`}
          aria-pressed={active}
          onClick={() => onSelectOp(item)}
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
            width: "100%",
            padding: "5px 7px",
            borderRadius: 2,
            border: active ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
            backgroundColor: active ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
            color: "var(--ttd-ink-dark)",
            textAlign: "left",
            cursor: "pointer",
          }}
        >
          <img src={item.icon} alt="" width={18} height={18} style={{ flexShrink: 0 }} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <strong style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
              {uiText(lang, item.en, item.vi, item.zh)}
            </strong>
            <span style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {uiText(lang, item.hintEn, item.hintVi, item.hintZh)}
            </span>
          </div>
        </button>
        {active && item.flagLabelEn !== undefined && (
          <GodModeOpFlagToggle lang={lang} op={item} checked={opFlag} disabled={busyCmd} onChange={onChangeOpFlag} />
        )}
      </div>
    );
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="god-sculpt-tab">
      {/* Dark-Wood Target Cultivator Portrait Card */}
      <div
        data-testid="god-target-portrait-card"
        style={{
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: 8,
          borderRadius: 2,
          backgroundColor: "var(--ttd-lacquer-header)",
          border: "1px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-text)",
        }}
      >
        <img
          src={portraitUrl}
          alt=""
          width={44}
          height={54}
          style={{ flexShrink: 0, borderRadius: 2, objectFit: "cover", objectPosition: "top center", border: "1.5px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)" }}
        />
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-tab)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {char !== null ? char.name : targetId.trim().length > 0 ? targetId.trim() : uiText(lang, "Target Cultivator", "Tu Sĩ Mục Tiêu", "目标修士")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {char !== null
              ? `${formatRealm(char.realm_index, lang)} · L${char.level}`
              : uiText(lang, "Pick or click a cultivator on map", "Chọn hoặc nhấp tu sĩ trên bản đồ", "选择或在地图点选修士")}
          </span>
          <div style={{ display: "flex", gap: 4, marginTop: 2, flexWrap: "wrap" }}>
            <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={onPickTarget}>
              {uiText(lang, "Pick", "Chọn", "选择")}
            </button>
            <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-god-sculpt-pick-map" onClick={() => onPickOnMap("npc", "target")}>
              {uiText(lang, "Pick on Map", "Chọn bản đồ", "地图点选")}
            </button>
            <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-god-sync-open-sheet" onClick={onSyncOpenSheet}>
              {uiText(lang, "Sync Sheet", "Đồng bộ Hồ sơ", "同步面板")}
            </button>
            {onPickSecondary !== undefined && selectedOp?.needsSecondary && (
              <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-god-sculpt-pick-secondary" onClick={onPickSecondary}>
                {uiText(lang, "Pick 2nd", "Chọn phụ", "选次目标")}
              </button>
            )}
            {isPersonTarget && (
              <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => navigateToWindow("character", targetId.trim())}>
                {uiText(lang, "Open Sheet", "Mở Hồ Sơ", "人物面板")}
              </button>
            )}
          </div>
        </div>
      </div>

      {/* Accordion 1: Spirit Stones (SpinBox + 1k/10k/100k/1M + live Grant AND Drain previews) */}
      <details open style={ACCORDION_STYLE} data-testid="god-accordion-stones">
        <summary style={SUMMARY_STYLE}>{uiText(lang, "Spirit Stones", "Linh Thạch", "灵石赐予与扣除")}</summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>{uiText(lang, "Amount (LT):", "Số lượng:", "灵石数：")}</span>
            <input
              type="number"
              min={1}
              max={1_000_000}
              step={100}
              value={deltaAmt}
              data-testid="god-stones-spinbox"
              onChange={(ev) => onSetAmount(ev.target.value)}
              style={{
                flex: 1,
                height: "var(--ttd-control-h-compact)",
                padding: "0 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-base)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-xs)",
                fontVariantNumeric: "tabular-nums",
              }}
            />
          </div>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }}>
            {STONE_PRESETS.map((p) => (
              <button key={p.label} type="button" className="ttd-wood-btn" data-testid={`btn-god-stones-preset-${p.label}`} style={{ padding: "3px 4px", fontSize: "var(--ttd-text-xs)" }} onClick={() => onSetAmount(String(p.value))}>
                {p.label}
              </button>
            ))}
          </div>

          {char !== null && (
            <div data-testid="god-stones-preview" style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              <div>
                {uiText(lang, "Grant: ", "Ban: ", "赐予：")}
                <strong>{formatLt(char.balance_lt, lang)}</strong> →{" "}
                <strong style={{ color: "var(--ttd-delta-pos)" }}>{formatLt(char.balance_lt + deltaAmt, lang)}</strong>
              </div>
              <div>
                {uiText(lang, "Drain: ", "Rút: ", "扣除：")}
                <strong>{formatLt(char.balance_lt, lang)}</strong> →{" "}
                <strong style={{ color: "var(--ttd-cinnabar)" }}>{formatLt(Math.max(0, char.balance_lt - deltaAmt), lang)}</strong>
              </div>
            </div>
          )}

          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            {grantOp !== undefined && (
              <button type="button" className="ttd-wood-btn" disabled={busyCmd || !sandboxOn} data-testid="god-op-grant_stones" onClick={() => { onSelectOp(grantOp); onExecuteOp(grantOp); }}>
                + {uiText(lang, "Grant Stones", "Ban Linh Thạch", "赐灵石")}
              </button>
            )}
            {drainOp !== undefined && (
              <button type="button" className="ttd-wood-btn" disabled={busyCmd || !sandboxOn} data-testid="god-op-drain_stones" onClick={() => { onSelectOp(drainOp); onExecuteOp(drainOp); }}>
                − {uiText(lang, "Drain Stones", "Rút Linh Thạch", "扣灵石")}
              </button>
            )}
          </div>
        </div>
      </details>

      {/* Accordion 2: Items & Named Artifacts */}
      <details style={ACCORDION_STYLE}>
        <summary style={SUMMARY_STYLE}>{uiText(lang, "Items & Named Artifacts", "Pháp Bảo & Vật Phẩm", "法宝与物品")}</summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }}>{itemOps.map(renderOpButton)}</div>
      </details>

      {/* Accordion 3: Cultivation & Realm */}
      <details style={ACCORDION_STYLE}>
        <summary style={SUMMARY_STYLE}>{uiText(lang, "Cultivation & Realm", "Tu Vi & Cảnh Giới", "修为与境界")}</summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }}>{cultOps.map(renderOpButton)}</div>
      </details>

      {/* Accordion 4: Body, Lifespan, Traits & Tribulation */}
      <details style={ACCORDION_STYLE}>
        <summary style={SUMMARY_STYLE}>{uiText(lang, "Body, Lifespan, Traits & Tribulation", "Thân Thể, Thọ Nguyên, Đặc Tính & Thiên Kiếp", "体魄、寿元、特质与天劫")}</summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }}>{bodyOps.map(renderOpButton)}</div>
      </details>
    </div>
  );
}
