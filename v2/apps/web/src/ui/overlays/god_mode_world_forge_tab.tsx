/**
 * v1 `World` and `Rules & Forge` tabs for `GodModeDrawer.tsx` (CRITICAL #4, Wave 25E Parity).
 *
 * - `World` tab: 4 world/sect decrees with `Pick on Map` buttons (`province`, `place`, `sect`)
 *   and interactive `opFlag` toggle for `shift_land_qi` (`Reset to 1.0`).
 * - `Rules & Forge` tab: mounts `<GodModeRulesPanel />` (4 presets, 6 synced slider+spinbox dials,
 *   `ChkBypassCaps` with confirm, `Reset 1.0×`, `Apply Rules`) plus 5 structured forge forms
 *   (`Create Cultivator`, `Drop Relic Lure`, `Found Sect`, `Bless Bloodline`, `Shatter Sect`)
 *   with proper selectors/spinboxes/caps and Pick-on-Map buttons (zero raw dev text grids).
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { GodModeStateView } from "@ttd/bridge-types";
import { uiText, type UiLang, type WindowCommandResult } from "../components/index.js";
import type { GodOpDef } from "./god_mode_catalog.js";
import { GodModeRulesPanel } from "./god_mode_rules_panel.js";
import { GodModeOpFlagToggle } from "./god_mode_seeds_section.js";
import {
  GOD_MAP_PICK_RESULT_EVENT,
  MAX_GOD_CREATED_CULTIVATORS,
  MAX_UNOWNED_MAP_RELICS,
  useGodSessionSnapshot,
  type GodMapPickMode,
  type GodMapPickResult,
} from "./god_mode_state_store.js";

const ELEMENTS = [
  { id: "kim", en: "Metal (Kim)", vi: "Kim", zh: "金" },
  { id: "moc", en: "Wood (Mộc)", vi: "Mộc", zh: "木" },
  { id: "thuy", en: "Water (Thủy)", vi: "Thủy", zh: "水" },
  { id: "hoa", en: "Fire (Hỏa)", vi: "Hỏa", zh: "火" },
  { id: "tho", en: "Earth (Thổ)", vi: "Thổ", zh: "土" },
] as const;

const REALMS = [
  { idx: 0, en: "Qi Refining (0)", vi: "Luyện Khí (0)", zh: "炼气 (0)" },
  { idx: 1, en: "Foundation (1)", vi: "Trúc Cơ (1)", zh: "筑基 (1)" },
  { idx: 2, en: "Golden Core (2)", vi: "Kết Đan (2)", zh: "结丹 (2)" },
  { idx: 3, en: "Nascent Soul (3)", vi: "Nguyên Anh (3)", zh: "元婴 (3)" },
  { idx: 4, en: "Deity Transf. (4)", vi: "Hóa Thần (4)", zh: "化神 (4)" },
] as const;

const ALIGNMENTS = [
  { id: "chinh", en: "Righteous", vi: "Chính Đạo", zh: "正道" },
  { id: "trung", en: "Neutral", vi: "Trung Lập", zh: "中立" },
  { id: "ta", en: "Demonic", vi: "Tà Đạo", zh: "魔道" },
] as const;

const TRAIT_OPTIONS = [
  { id: "", en: "(Random)", vi: "(Ngẫu nhiên)", zh: "（随机）" },
  { id: "kiem_tam", en: "Sword Heart", vi: "Kiếm Tâm", zh: "剑心" },
  { id: "tham_lam", en: "Greedy", vi: "Tham Lam", zh: "贪婪" },
  { id: "cuong_truc", en: "Upright", vi: "Cương Trực", zh: "刚直" },
  { id: "am_hiem", en: "Scheming", vi: "Âm Hiểm", zh: "阴险" },
  { id: "tu_tai", en: "Carefree", vi: "Tự Tại", zh: "自在" },
] as const;

const ACCORDION_STYLE: CSSProperties = {
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
  overflow: "hidden",
};

const SUMMARY_STYLE: CSSProperties = {
  padding: "6px 8px",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  cursor: "pointer",
  listStyle: "none",
  borderBottom: "1px solid var(--ttd-brass-line)",
  display: "flex",
  justifyContent: "space-between",
  alignItems: "center",
};

const FIELD_INPUT: CSSProperties = {
  width: "100%",
  height: 24,
  padding: "0 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-xs)",
};

export interface StructuredGodOpPayload {
  readonly op: string;
  readonly targetId?: string | null;
  readonly secondaryId?: string | null;
  readonly amount?: number | null;
  readonly text?: string | null;
  readonly flag?: boolean | null;
  readonly params?: Readonly<Record<string, string>> | null;
}

export interface GodModeWorldForgeTabProps {
  readonly lang: UiLang;
  readonly mode: "world" | "forge";
  readonly ops: readonly GodOpDef[];
  readonly selectedOpId: string;
  readonly opFlag: boolean;
  readonly data: GodModeStateView | null;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly onSelectOp: (op: GodOpDef) => void;
  readonly onChangeOpFlag: (next: boolean) => void;
  readonly onPickNpc: (cb: (pid: string) => void) => void;
  readonly onPickOnMap: (mode: GodMapPickMode, field: string) => void;
  readonly onDispatchStructuredOp: (payload: StructuredGodOpPayload) => void;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>, okSfx?: string) => Promise<void>;
}

export function GodModeWorldForgeTab({
  lang,
  mode,
  ops,
  selectedOpId,
  opFlag,
  data,
  busyCmd,
  sandboxOn,
  onSelectOp,
  onChangeOpFlag,
  onPickNpc,
  onPickOnMap,
  onDispatchStructuredOp,
  onRunAction,
}: GodModeWorldForgeTabProps) {
  const godSession = useGodSessionSnapshot();

  // Structured Forge Form states
  const [cultName, setCultName] = useState("Lâm Tiêu");
  const [cultElement, setCultElement] = useState("hoa");
  const [cultRealm, setCultRealm] = useState(2);
  const [cultPurse, setCultPurse] = useState(5000);
  const [cultSect, setCultSect] = useState("");
  const [cultTrait, setCultTrait] = useState("");
  const [cultPlace, setCultPlace] = useState("l1");

  const [relicName, setRelicName] = useState("Thiên Hỏa Cổ Kiếm");
  const [relicTier, setRelicTier] = useState(3);
  const [relicElement, setRelicElement] = useState("hoa");
  const [relicPlace, setRelicPlace] = useState("l1");

  const [sectName, setSectName] = useState("Thanh Vân Tông");
  const [sectFounder, setSectFounder] = useState("");
  const [sectAlignment, setSectAlignment] = useState("chinh");
  const [sectTreasury, setSectTreasury] = useState(50000);
  const [sectSeat, setSectSeat] = useState("l1");

  const [bloodlineName, setBloodlineName] = useState("Thiên Mệnh Huyết Mạch");
  const [bloodlineBearer, setBloodlineBearer] = useState("");
  const [bloodlineRenown, setBloodlineRenown] = useState(25);

  const [shatterSectId, setShatterSectId] = useState("s1");
  const [shatterConquerorId, setShatterConquerorId] = useState("");
  const [confirmShatter, setConfirmShatter] = useState(false);
  const [pendingForgeField, setPendingForgeField] = useState<string | null>(null);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onPickRes = (ev: Event): void => {
      const detail = (ev as CustomEvent<GodMapPickResult | undefined>).detail;
      if (detail === undefined) return;
      const field = detail.req?.field ?? pendingForgeField;
      if (!field) return;
      if (field === "forge_cult_place") setCultPlace(detail.entityId);
      else if (field === "forge_relic_place") setRelicPlace(detail.entityId);
      else if (field === "forge_sect_seat") setSectSeat(detail.entityId);
      else if (field === "forge_shatter_sect") setShatterSectId(detail.entityId);
      setPendingForgeField(null);
    };
    window.addEventListener(GOD_MAP_PICK_RESULT_EVENT, onPickRes);
    return () => window.removeEventListener(GOD_MAP_PICK_RESULT_EVENT, onPickRes);
  }, [pendingForgeField]);

  const requestForgeMapPick = (pickMode: GodMapPickMode, field: string): void => {
    setPendingForgeField(field);
    onPickOnMap(pickMode, field);
  };

  if (mode === "world") {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="god-world-tab">
        {ops.map((item) => {
          const isSelected = selectedOpId === item.op;
          return (
            <div key={item.op} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              <button
                type="button"
                disabled={busyCmd}
                data-testid={`god-op-${item.op}`}
                aria-pressed={isSelected}
                onClick={() => onSelectOp(item)}
                style={{
                  display: "flex",
                  alignItems: "flex-start",
                  gap: 7,
                  padding: "6px 8px",
                  borderRadius: 2,
                  border: isSelected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                  backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-card)",
                  color: "var(--ttd-ink-dark)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <img src={item.icon} alt="" width={18} height={18} style={{ flexShrink: 0, marginTop: 1 }} />
                <span style={{ flex: 1, minWidth: 0 }}>
                  <strong style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, item.en, item.vi, item.zh)}
                  </strong>
                  <span style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
                    {uiText(lang, item.hintEn, item.hintVi, item.hintZh)}
                  </span>
                </span>
              </button>
              {isSelected && (
                <div style={{ display: "flex", flexDirection: "column", gap: 4, paddingLeft: 4 }}>
                  {item.flagLabelEn !== undefined && (
                    <GodModeOpFlagToggle lang={lang} op={item} checked={opFlag} disabled={busyCmd} onChange={onChangeOpFlag} />
                  )}
                  <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
                    {item.op === "shift_land_qi" && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-world-pick-place" onClick={() => onPickOnMap("place", "target")}>
                        {uiText(lang, "Pick Place on Map", "Chọn địa điểm bản đồ", "地图选地点")}
                      </button>
                    )}
                    {item.op === "trigger_world_cycle" && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-world-pick-province" onClick={() => onPickOnMap("province", "target")}>
                        {uiText(lang, "Pick Province on Map", "Chọn châu quận bản đồ", "地图选州郡")}
                      </button>
                    )}
                    {(item.op === "edit_sect_politics" || item.op === "edit_sect_treasury") && (
                      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }} data-testid={`btn-world-pick-sect-${item.op}`} onClick={() => onPickOnMap("sect", "target")}>
                        {uiText(lang, "Pick Sect on Map", "Chọn tông môn bản đồ", "地图选宗门")}
                      </button>
                    )}
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="god-forge-tab">
      {/* Storyteller Rules (4 presets, 6 dials, Bypass Caps, Reset 1.0x, Apply Rules) */}
      <GodModeRulesPanel
        lang={lang}
        currentPreset={data?.storyteller_preset ?? "standard"}
        busyCmd={busyCmd}
        sandboxOn={sandboxOn}
        onRunAction={onRunAction}
      />

      {/* Form 1: Create Cultivator */}
      <details style={ACCORDION_STYLE} data-testid="god-forge-create-cultivator">
        <summary style={SUMMARY_STYLE}>
          <span>{uiText(lang, "Create Cultivator", "Tạo Tu Sĩ Mới", "化生新修")}</span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {godSession.createdCultivatorCount}/{MAX_GOD_CREATED_CULTIVATORS}
          </span>
        </summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
          <input type="text" style={FIELD_INPUT} value={cultName} onChange={(e) => setCultName(e.target.value)} placeholder={uiText(lang, "Cultivator name", "Tên tu sĩ", "修士名号")} data-testid="forge-cult-name" />
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <select style={FIELD_INPUT} value={cultElement} onChange={(e) => setCultElement(e.target.value)} data-testid="forge-cult-element">
              {ELEMENTS.map((el) => (<option key={el.id} value={el.id}>{uiText(lang, el.en, el.vi, el.zh)}</option>))}
            </select>
            <select style={FIELD_INPUT} value={cultRealm} onChange={(e) => setCultRealm(Number(e.target.value))} data-testid="forge-cult-realm">
              {REALMS.map((r) => (<option key={r.idx} value={r.idx}>{uiText(lang, r.en, r.vi, r.zh)}</option>))}
            </select>
            <input type="number" min={0} max={1_000_000} step={500} style={FIELD_INPUT} value={cultPurse} onChange={(e) => setCultPurse(Number(e.target.value) || 0)} placeholder="Purse LT" data-testid="forge-cult-purse" />
            <select style={FIELD_INPUT} value={cultTrait} onChange={(e) => setCultTrait(e.target.value)} data-testid="forge-cult-trait">
              {TRAIT_OPTIONS.map((t) => (<option key={t.id} value={t.id}>{uiText(lang, t.en, t.vi, t.zh)}</option>))}
            </select>
          </div>
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={cultSect} onChange={(e) => setCultSect(e.target.value)} placeholder={uiText(lang, "Optional Sect (s*)", "Tông môn (tùy chọn)", "可选宗门 (s*)")} />
            <input type="text" style={{ ...FIELD_INPUT, width: 68 }} value={cultPlace} onChange={(e) => setCultPlace(e.target.value)} placeholder="Place (l*)" data-testid="forge-cult-place" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => requestForgeMapPick("place", "forge_cult_place")}>
              {uiText(lang, "Map", "Bản đồ", "地图")}
            </button>
          </div>
          <button
            type="button"
            className="ttd-btn-gold"
            disabled={busyCmd || !sandboxOn || godSession.createdCultivatorCount >= MAX_GOD_CREATED_CULTIVATORS}
            data-testid="btn-forge-create-cultivator"
            onClick={() => {
              const params: Record<string, string> = {
                element: cultElement,
                purse: String(Math.max(0, Math.round(cultPurse))),
              };
              if (cultSect.trim().length > 0) params["sect_id"] = cultSect.trim();
              if (cultTrait.trim().length > 0) params["trait_id"] = cultTrait.trim();
              onDispatchStructuredOp({
                op: "create_cultivator",
                targetId: cultPlace,
                amount: cultRealm,
                text: cultName.trim() || "Heaven-Born Wanderer",
                params,
              });
            }}
          >
            {uiText(lang, "Forge Cultivator", "Tạo Tu Sĩ", "化生修士")}
          </button>
        </div>
      </details>

      {/* Form 2: Drop Relic Lure */}
      <details style={ACCORDION_STYLE} data-testid="god-forge-drop-relic">
        <summary style={SUMMARY_STYLE}>
          <span>{uiText(lang, "Drop Relic Lure", "Rải Mồi Di Bảo", "投放古宝诱饵")}</span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {godSession.droppedRelicCount}/{MAX_UNOWNED_MAP_RELICS}
          </span>
        </summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
          <input type="text" style={FIELD_INPUT} value={relicName} onChange={(e) => setRelicName(e.target.value)} placeholder={uiText(lang, "Relic name", "Tên cổ bảo", "古宝名")} data-testid="forge-relic-name" />
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <input type="number" min={1} max={4} step={1} style={FIELD_INPUT} value={relicTier} onChange={(e) => setRelicTier(Math.max(1, Math.min(4, Number(e.target.value) || 1)))} data-testid="forge-relic-tier" />
            <select style={FIELD_INPUT} value={relicElement} onChange={(e) => setRelicElement(e.target.value)} data-testid="forge-relic-element">
              {ELEMENTS.map((el) => (<option key={el.id} value={el.id}>{uiText(lang, el.en, el.vi, el.zh)}</option>))}
            </select>
          </div>
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={relicPlace} onChange={(e) => setRelicPlace(e.target.value)} placeholder="Drop site (l*)" data-testid="forge-relic-place" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-forge-relic-pick-map" onClick={() => requestForgeMapPick("tile_drop", "forge_relic_place")}>
              {uiText(lang, "Pick Drop Site", "Chọn điểm rơi", "地图选落点")}
            </button>
          </div>
          <button
            type="button"
            className="ttd-btn-gold"
            disabled={busyCmd || !sandboxOn || godSession.droppedRelicCount >= MAX_UNOWNED_MAP_RELICS}
            data-testid="btn-forge-drop-relic"
            onClick={() => onDispatchStructuredOp({
              op: "drop_relic_lure",
              targetId: relicPlace,
              amount: relicTier,
              text: relicName.trim() || "Fallen Heaven Relic",
              params: { element: relicElement },
            })}
          >
            {uiText(lang, "Drop Relic Lure", "Rải Di Bảo", "投放古宝")}
          </button>
        </div>
      </details>

      {/* Form 3: Found Sect */}
      <details style={ACCORDION_STYLE} data-testid="god-forge-found-sect">
        <summary style={SUMMARY_STYLE}><span>{uiText(lang, "Found Sect", "Lập Tông Môn", "开宗立派")}</span></summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
          <input type="text" style={FIELD_INPUT} value={sectName} onChange={(e) => setSectName(e.target.value)} placeholder={uiText(lang, "Sect name", "Tên tông môn", "宗门名称")} data-testid="forge-sect-name" />
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={sectFounder} onChange={(e) => setSectFounder(e.target.value)} placeholder={uiText(lang, "Founder (p*)", "Tông chủ (p*)", "开山祖师 (p*)")} data-testid="forge-sect-founder" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => onPickNpc(setSectFounder)}>
              {uiText(lang, "Pick", "Chọn", "选择")}
            </button>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <select style={FIELD_INPUT} value={sectAlignment} onChange={(e) => setSectAlignment(e.target.value)} data-testid="forge-sect-alignment">
              {ALIGNMENTS.map((al) => (<option key={al.id} value={al.id}>{uiText(lang, al.en, al.vi, al.zh)}</option>))}
            </select>
            <input type="number" min={0} max={1_000_000} step={5000} style={FIELD_INPUT} value={sectTreasury} onChange={(e) => setSectTreasury(Number(e.target.value) || 0)} data-testid="forge-sect-treasury" />
          </div>
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={sectSeat} onChange={(e) => setSectSeat(e.target.value)} placeholder="Seat place (l*)" data-testid="forge-sect-seat" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => requestForgeMapPick("place", "forge_sect_seat")}>
              {uiText(lang, "Map", "Bản đồ", "地图")}
            </button>
          </div>
          <button
            type="button"
            className="ttd-btn-gold"
            disabled={busyCmd || !sandboxOn || sectFounder.trim().length === 0}
            data-testid="btn-forge-found-sect"
            onClick={() => onDispatchStructuredOp({
              op: "found_sect",
              targetId: sectFounder.trim(),
              secondaryId: sectSeat.trim(),
              amount: sectTreasury,
              text: sectName.trim() || "Celestial Mandate Sect",
              params: { alignment: sectAlignment },
            })}
          >
            {uiText(lang, "Found Sect", "Lập Tông", "开宗立派")}
          </button>
        </div>
      </details>

      {/* Form 4: Bless Bloodline */}
      <details style={ACCORDION_STYLE} data-testid="god-forge-bless-bloodline">
        <summary style={SUMMARY_STYLE}><span>{uiText(lang, "Bless Bloodline", "Chúc Phúc Huyết Mạch", "赐福血脉")}</span></summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
          <input type="text" style={FIELD_INPUT} value={bloodlineName} onChange={(e) => setBloodlineName(e.target.value)} placeholder={uiText(lang, "Lineage name", "Tên huyết mạch", "血脉名")} data-testid="forge-bloodline-name" />
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={bloodlineBearer} onChange={(e) => setBloodlineBearer(e.target.value)} placeholder={uiText(lang, "Bearer (p*)", "Người mang huyết mạch (p*)", "血脉承载者 (p*)")} data-testid="forge-bloodline-bearer" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => onPickNpc(setBloodlineBearer)}>
              {uiText(lang, "Pick", "Chọn", "选择")}
            </button>
          </div>
          <input type="number" min={0} max={250} step={5} style={FIELD_INPUT} value={bloodlineRenown} onChange={(e) => setBloodlineRenown(Math.max(0, Math.min(250, Number(e.target.value) || 0)))} data-testid="forge-bloodline-renown" />
          <button
            type="button"
            className="ttd-btn-gold"
            disabled={busyCmd || !sandboxOn || bloodlineBearer.trim().length === 0}
            data-testid="btn-forge-bless-bloodline"
            onClick={() => onDispatchStructuredOp({ op: "bless_bloodline", targetId: bloodlineBearer.trim(), amount: bloodlineRenown, text: bloodlineName.trim() })}
          >
            {uiText(lang, "Bless Bloodline", "Chúc Phúc", "赐福血脉")}
          </button>
        </div>
      </details>

      {/* Form 5: Shatter Sect (with irreversibility warning + Cancel-first confirm) */}
      <details style={ACCORDION_STYLE} data-testid="god-forge-shatter-sect">
        <summary style={SUMMARY_STYLE}><span>{uiText(lang, "Shatter Sect", "Đánh Tan Tông Môn", "覆灭宗门")}</span></summary>
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
          <div style={{ display: "flex", gap: 4 }}>
            <input type="text" style={{ ...FIELD_INPUT, flex: 1 }} value={shatterSectId} onChange={(e) => setShatterSectId(e.target.value)} placeholder={uiText(lang, "Target Sect (s*)", "Tông môn mục tiêu (s*)", "目标宗门 (s*)")} data-testid="forge-shatter-sect" />
            <button type="button" className="ttd-wood-btn" style={{ padding: "0 6px", fontSize: "var(--ttd-text-xs)" }} data-testid="btn-forge-shatter-pick-map" onClick={() => requestForgeMapPick("sect", "forge_shatter_sect")}>
              {uiText(lang, "Pick Sect", "Chọn tông", "选宗门")}
            </button>
          </div>
          <input type="text" style={FIELD_INPUT} value={shatterConquerorId} onChange={(e) => setShatterConquerorId(e.target.value)} placeholder={uiText(lang, "Optional Conqueror Sect (s*)", "Tông chinh phục (tùy chọn)", "可选征服宗门 (s*)")} data-testid="forge-shatter-conqueror" />
          <div style={{ color: "var(--ttd-cinnabar)", lineHeight: 1.3 }}>
            {uiText(lang, "Warning: Dissolves the sect permanently and leaves a ruin. Reversible only via Divine Checkpoint rollback.", "Cảnh báo: Xóa sổ tông môn vĩnh viễn và để lại phế tích. Chỉ hoàn tác bằng điểm lưu Thiên Đạo.", "警告：此敕令将永久覆灭该宗门并留下废墟，仅可通过天道检查点回溯。")}
          </div>
          {confirmShatter ? (
            <div style={{ display: "flex", justifyContent: "flex-end", gap: 6 }}>
              <button type="button" className="ttd-wood-btn" data-testid="btn-forge-shatter-cancel" onClick={() => setConfirmShatter(false)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd || !sandboxOn}
                data-testid="btn-forge-shatter-confirm"
                onClick={() => {
                  setConfirmShatter(false);
                  onDispatchStructuredOp({ op: "shatter_sect", targetId: shatterSectId.trim(), secondaryId: shatterConquerorId.trim() || null });
                }}
              >
                {uiText(lang, "Confirm Shatter", "Xác Nhận Đánh Tan", "确认覆灭")}
              </button>
            </div>
          ) : (
            <button type="button" className="ttd-wood-btn" disabled={busyCmd || !sandboxOn || shatterSectId.trim().length === 0} data-testid="btn-forge-shatter-arm" onClick={() => setConfirmShatter(true)}>
              {uiText(lang, "Shatter Sect...", "Đánh Tan Tông Môn...", "覆灭宗门...")}
            </button>
          )}
        </div>
      </details>
    </div>
  );
}
