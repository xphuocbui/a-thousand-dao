/**
 * `Equipment` tab for the Character Window matching v1 `character_window.gd` (`V07 CHAR-P0-06`):
 * - 2-column grid: `Đạo Đồ` summary card + `Gear` card (slot label column, `24px` icon,
 *   rarity-colored name, grade/Natal tag) + `Crafts` summary card.
 * - Active Formation launcher & collapsible fallback `CharacterCongPhapEditor`.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  humanizeSlug,
  navigateToWindow,
  rarityColorVar,
  resolveItemIcon,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { CharacterCongPhapEditor } from "./CharacterCongPhapEditor.js";
import {
  iconSocketStyle,
  isCongPhapSlotFilled,
  openFormationBoard,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

const CRAFT_WAYS = [
  { id: "artifacts", en: "Way of Artifacts", vi: "Luyện Khí", zh: "炼器", target: "refining", section: "recipes", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "alchemy", en: "Way of Alchemy", vi: "Luyện Đan", zh: "炼丹", target: "refining", section: "alchemy", icon: "/assets/icons/symbols/sym_dan_doc.png" },
  { id: "talismans", en: "Way of Talismans", vi: "Chế Phù", zh: "制符", target: "talismans", section: "draw", icon: "/assets/icons/symbols/sym_scroll.png" },
  { id: "formations", en: "Way of Formations", vi: "Trận Pháp", zh: "阵法", target: "fight", section: "formation", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "herbology", en: "Way of Herbology", vi: "Linh Dược", zh: "灵植", target: "abode", section: "plots", icon: "/assets/icons/hud/res_lifespan.png" },
] as const;

export function CharacterEquipmentTab({
  data,
  lang,
  locked = false,
  onRefetch,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onRefetch?: () => void;
}) {
  const filledManuals = data.cong_phap.filter(isCongPhapSlotFilled).length;
  const [quickEditorOpen, setQuickEditorOpen] = useState(false);

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-equipment-tab">
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.05fr) minmax(0, 0.95fr)", gap: 8, alignItems: "start" }}>
        {/* LEFT COLUMN: ĐẠO ĐỒ + CRAFTS */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
          <section style={CHAR_INSET_STYLE} data-testid="character-equipment-daodo-card">
            <div style={CHAR_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/ui/win_dao_do.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                {lang === "zh_CN" ? "道图" : "ĐẠO ĐỒ"}
              </span>
            </div>
            <BrassDivider />
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {trChar(
                lang,
                "Open marks and unspent Đạo Đồ points are managed inside the celestial astrolabe view.",
                "Ấn ký đã mở và điểm Đạo Đồ chưa dùng được xem trong tinh bàn Đạo Đồ.",
                "已点亮道印与剩余道图点数请在道图界面查看。",
              )}
            </div>
            <div style={{ display: "flex", justifyContent: "flex-start" }}>
              <button
                type="button"
                className="ttd-wood-btn"
                onClick={() => navigateToWindow("dao_do", data.person_id)}
              >
                <img src="/assets/icons/ui/win_dao_do.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                {trChar(lang, "Open Đạo Đồ", "Mở Đạo Đồ", "打开道图")}
              </button>
            </div>
          </section>

          <section style={CHAR_INSET_STYLE} data-testid="character-equipment-crafts-card">
            <div style={CHAR_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/symbols/sym_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                {trChar(lang, "CRAFTS", "BÁCH NGHỆ", "百艺")}
              </span>
            </div>
            <BrassDivider />
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {CRAFT_WAYS.map((cw) => (
                <div
                  key={cw.id}
                  style={{
                    ...CHAR_TILE_STYLE,
                    alignItems: "center",
                    justifyContent: "space-between",
                    padding: "4px 7px",
                    fontSize: "var(--ttd-text-small)",
                  }}
                >
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <span style={iconSocketStyle(22)}>
                      <img src={cw.icon} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                    </span>
                    <span style={{ fontWeight: 600 }}>{trChar(lang, cw.en, cw.vi, cw.zh)}</span>
                  </span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    data-testid={`btn-craft-way-${cw.id}`}
                    onClick={() => navigateToWindow(cw.target, data.person_id, cw.section)}
                  >
                    {trChar(lang, "Open ›", "Mở ›", "前往 ›")}
                  </button>
                </div>
              ))}
            </div>
          </section>
        </div>

        {/* RIGHT COLUMN: EQUIPPED GEAR + ACTIVE FORMATION */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
          <section style={CHAR_INSET_STYLE}>
            <div style={CHAR_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/ui/win_inventory.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                {trChar(lang, "GEAR", "PHÁP BẢO", "法宝装备")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
                {data.gear.length}
              </span>
            </div>
            <BrassDivider />
            {data.gear.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "No equipped artifacts.", "Chưa trang bị pháp bảo.", "尚未装备法宝。")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.gear.map((g, idx) => {
                  const hasItem = g.item_name !== null && g.item_name.trim().length > 0;
                  const rarityTint = hasItem ? rarityColorVar(g.grade) : "var(--ttd-ink-muted)";
                  const iconUrl = resolveItemIcon(g.item_name ?? g.slot, g.slot, null, g.grade);
                  const displayName = g.item_name ?? trChar(lang, "Empty", "Trống", "空");
                  const canInspect = hasItem && g.item_id !== null && g.item_id.length > 0;
                  const tipKey = canInspect ? `item:${g.item_id}` : `ui:char:gear:${g.slot}:${idx}`;
                  return (
                    <span
                      key={`${g.slot}:${g.item_id ?? idx}`}
                      style={{ display: "flex", width: "100%" }}
                      {...createTooltipTriggerProps<HTMLSpanElement>({
                        entityKey: tipKey,
                        inlineFallback: buildInlineTooltip(
                          tipKey,
                          displayName,
                          hasItem
                            ? `${humanizeSlug(g.slot)} · G${g.grade}${g.controlled ? ` · ${trChar(lang, "Controlled", "Khống chế", "已御使")}` : ` · ${trChar(lang, "Uncontrolled", "Chưa thuần", "未御使")}`}`
                            : trChar(lang, "Empty equipment slot.", "Ô trang bị đang trống.", "空置装备槽位。"),
                        ),
                      })}
                    >
                      <button
                        type="button"
                        disabled={!canInspect}
                        data-testid={`char-gear-row-${g.slot}`}
                        onClick={() => {
                          if (canInspect) navigateToWindow("inventory", g.item_id!);
                        }}
                        style={{
                          ...CHAR_TILE_STYLE,
                          width: "100%",
                          alignItems: "center",
                          gap: 8,
                          padding: "5px 7px",
                          fontSize: "var(--ttd-text-small)",
                          textAlign: "left",
                          fontFamily: "var(--ttd-font-body)",
                          cursor: canInspect ? "pointer" : "default",
                        }}
                      >
                        <span style={{ width: 76, flexShrink: 0, fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                          {humanizeSlug(g.slot)}
                        </span>
                        <span style={iconSocketStyle(24)}>
                          <img src={iconUrl} alt="" width={20} height={20} decoding="sync" style={{ objectFit: "contain" }} />
                        </span>
                        <span style={{ flex: 1, minWidth: 0, fontWeight: hasItem ? 700 : 500, color: rarityTint, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {displayName}
                        </span>
                        {hasItem && (
                          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", flexShrink: 0 }}>
                            G{g.grade}
                          </span>
                        )}
                      </button>
                    </span>
                  );
                })}
              </div>
            )}
          </section>

          <section style={CHAR_INSET_STYLE}>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
              <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <span style={iconSocketStyle(32)}>
                  <img src="/assets/icons/items/diagram_manual.png" alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                </span>
                <div>
                  <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                    {trChar(lang, "Active Formation", "Trận Đồ Hiện Tại", "当前阵图")}: {data.formation.diagram_name}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {data.formation.slotted_arts} {trChar(lang, "slotted arts", "pháp thuật đã khảm", "已嵌法术")}
                  </div>
                </div>
              </div>
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={!data.is_player}
                onClick={() => openFormationBoard()}
              >
                {trChar(lang, "Edit", "Mở", "编辑")}
              </button>
            </div>
          </section>
        </div>
      </div>

      {/* Collapsible slot editor fallback (primary editing now lives on Overview 64×64 cards) */}
      <section style={CHAR_INSET_STYLE}>
        <details
          open={quickEditorOpen}
          onToggle={(ev) => setQuickEditorOpen(ev.currentTarget.open)}
        >
          <summary
            data-testid="character-cong-phap-quick-editor-summary"
            style={{ ...CHAR_SUBHEAD_STYLE, cursor: "pointer", listStyle: "none", userSelect: "none" }}
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
              <svg
                width={12}
                height={12}
                viewBox="0 0 12 12"
                aria-hidden="true"
                style={{
                  flexShrink: 0,
                  transform: quickEditorOpen ? "rotate(90deg)" : "rotate(0deg)",
                  transition: "transform 140ms ease-out",
                }}
              >
                <path
                  d="M4 2.5L8 6L4 9.5"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth={1.6}
                  strokeLinecap="round"
                  strokeLinejoin="round"
                />
              </svg>
              <span>{trChar(lang, "CÔNG PHÁP SLOTS (QUICK EDITOR)", "CÔNG PHÁP (CHỈNH NHANH)", "功法槽位（快捷编辑）")}</span>
            </span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              <span style={{ fontStyle: "italic", fontWeight: 400 }}>
                {quickEditorOpen
                  ? trChar(lang, "Click to collapse", "Nhấn để thu gọn", "点击收起")
                  : trChar(lang, "Click to expand", "Nhấn để mở rộng", "点击展开")}
              </span>
              <span>
                {filledManuals} / {data.cong_phap.length}
              </span>
            </span>
          </summary>
          <div style={{ marginTop: 6, display: "flex", flexDirection: "column", gap: 6 }}>
            <BrassDivider />
            <CharacterCongPhapEditor
              data={data}
              lang={lang}
              locked={locked}
              {...(onRefetch !== undefined ? { onRefetch } : {})}
            />
          </div>
        </details>
      </section>
    </div>
  );
}
