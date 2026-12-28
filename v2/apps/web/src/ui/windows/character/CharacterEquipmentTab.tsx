/**
 * `Equipment` tab for the Character Window matching v1 `character_window.gd:7726-8240`:
 * - Left column: `<CharacterEquipmentDaoCrafts />` (real Đạo Đồ + Crafts).
 * - Right column: `Gear` card with `Natal` active/paused badge + tenure tooltip,
 *   `GearMatchPill`, etched empty RPG paperdoll slots, and Active Formation bar.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useState } from "react";
import type { CharacterView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import {
  formatNum,
  humanizeSlug,
  navigateToWindow,
  rarityColorVar,
  resolveItemIcon,
  useWindowQuery,
  type UiLang,
} from "../../components/index.js";
import {
  buildInlineTooltip,
  createItemCardTooltipTriggerProps,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import { CharacterCongPhapEditor } from "./CharacterCongPhapEditor.js";
import { CharacterEquipmentDaoCrafts } from "./CharacterEquipmentDaoCrafts.js";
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

const EMPTY_SLOT_SPECS = [
  { key: "weapon", index: 0, en: "Weapon", vi: "Vũ khí", zh: "兵器", icon: "/assets/icons/symbols/sym_artifact.png" },
  { key: "armour", index: 0, en: "Armour", vi: "Hộ giáp", zh: "护甲", icon: "/assets/icons/symbols/sym_def.png" },
  { key: "ring", index: 0, en: "Ring 1", vi: "Nhẫn 1", zh: "指环 1", icon: "/assets/icons/symbols/sym_rarity_star.png" },
  { key: "ring", index: 1, en: "Ring 2", vi: "Nhẫn 2", zh: "指环 2", icon: "/assets/icons/symbols/sym_rarity_star.png" },
  { key: "necklace", index: 0, en: "Necklace", vi: "Ngọc bội", zh: "颈饰", icon: "/assets/icons/symbols/sym_rarity_star.png" },
  { key: "extra", index: 0, en: "Extra Slot", vi: "Ô phụ", zh: "额外槽", icon: "/assets/icons/symbols/sym_ward.png" },
] as const;

function normalizeGearSlotFamily(rawSlot: string): string {
  const s = rawSlot.trim().toLowerCase();
  if (s === "weapon" || s.startsWith("weapon")) return "weapon";
  if (s === "armour" || s === "armor" || s === "robe") return "armour";
  if (s === "ring" || s.startsWith("ring")) return "ring";
  if (s === "necklace" || s === "pendant" || s === "accessory") return "necklace";
  return "extra";
}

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

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    `equip_inv:${data.person_id}`,
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
    data.is_player,
  );

  const invById = new Map<string, ItemCardDto>();
  for (const it of invQuery.data?.items ?? []) {
    invById.set(it.id, it);
  }

  const occupiedCounts = new Map<string, number>();
  for (const g of data.gear) {
    if (g.item_name !== null && g.item_name.trim().length > 0) {
      const fam = normalizeGearSlotFamily(g.slot);
      occupiedCounts.set(fam, (occupiedCounts.get(fam) ?? 0) + 1);
    }
  }
  const emptyPaperdollSlots = EMPTY_SLOT_SPECS.filter(
    (sp) => (occupiedCounts.get(sp.key) ?? 0) <= sp.index,
  );

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-equipment-tab">
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.05fr) minmax(0, 0.95fr)", gap: 8, alignItems: "start" }}>
        <CharacterEquipmentDaoCrafts data={data} lang={lang} />

        {/* RIGHT COLUMN: EQUIPPED GEAR + NATAL/MATCH BADGES + ETCHED EMPTY PAPERDOLL SLOTS */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
          <section style={CHAR_INSET_STYLE}>
            <div style={CHAR_SUBHEAD_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/ui/win_inventory.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                {trChar(lang, "GEAR", "PHÁP BẢO", "法宝装备")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
                {data.gear.filter((g) => g.item_name !== null && g.item_name.trim().length > 0).length}
              </span>
            </div>
            <BrassDivider />
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.gear.map((g, idx) => {
                const hasItem = g.item_name !== null && g.item_name.trim().length > 0;
                const hydrated = g.item_id ? invById.get(g.item_id) : undefined;
                const gExt = g as typeof g & {
                  readonly is_natal?: boolean;
                  readonly natal_paused?: boolean;
                  readonly natal_seasons?: number;
                  readonly natal_bonus_pct?: number;
                };
                const isNatal = gExt.is_natal === true || hydrated?.is_natal === true;
                const natalPaused = gExt.natal_paused === true || (isNatal && !g.controlled);
                const natalBonusPct = gExt.natal_bonus_pct ?? (isNatal && !natalPaused ? 10 : 0);
                const natalSeasons = gExt.natal_seasons ?? 0;

                const matchHit = (data.preflight?.scoped_matches ?? []).find(
                  (m) => (g.item_id !== null && m.source_id === g.item_id) || (g.item_name !== null && m.source_name === g.item_name),
                );

                const rarityTint = hasItem ? rarityColorVar(hydrated?.rarity ?? g.grade) : "var(--ttd-ink-muted)";
                const iconUrl = resolveItemIcon(g.item_name ?? g.slot, g.slot, hydrated?.element ?? null, hydrated?.rarity ?? g.grade);
                const displayName = g.item_name ?? trChar(lang, "Empty", "Trống", "空");
                const canInspect = hasItem && g.item_id !== null && g.item_id.length > 0;
                const tipKey = `ui:char:gear:${g.slot}:${idx}`;
                const gearTipProps =
                  hydrated !== undefined
                    ? createItemCardTooltipTriggerProps<HTMLSpanElement>({
                        item: hydrated,
                        lang,
                        placement: "right",
                        ...(isNatal ? { natalInfo: { seasons: natalSeasons, bonusPct: natalBonusPct, paused: natalPaused } } : {}),
                      })
                    : createTooltipTriggerProps<HTMLSpanElement>({
                        entityKey: tipKey,
                        inlineFallback: buildInlineTooltip(
                          tipKey,
                          displayName,
                          hasItem
                            ? `${humanizeSlug(g.slot)} · G${g.grade}${g.controlled ? ` · ${trChar(lang, "Controlled", "Khống chế", "已御使")}` : ` · ${trChar(lang, "Uncontrolled", "Chưa thuần", "未御使")}`}`
                            : trChar(lang, "Empty equipment slot.", "Ô trang bị đang trống.", "空置装备槽位。"),
                        ),
                      });

                return (
                  <div key={`${g.slot}:${g.item_id ?? idx}`} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                    <span
                      style={{ display: "flex", width: "100%" }}
                      {...gearTipProps}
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

                    {(isNatal || matchHit !== undefined) && (
                      <div style={{ display: "flex", flexWrap: "wrap", gap: 4, paddingLeft: 84 }}>
                        {isNatal && (
                          <span
                            tabIndex={0}
                            data-testid={`gear-natal-badge-${g.slot}`}
                            {...createTooltipTriggerProps<HTMLSpanElement>({
                              entityKey: `ui:char:natal:${g.item_id ?? g.slot}`,
                              inlineFallback: buildInlineTooltip(
                                `ui:char:natal:${g.item_id ?? g.slot}`,
                                trChar(lang, "Natal Treasure (Bản Mệnh Pháp Bảo)", "Bản Mệnh Pháp Bảo", "本命法宝"),
                                trChar(
                                  lang,
                                  `Bonded tenure: ${natalSeasons} seasons · ${natalPaused ? "Paused while unequipped or uncontrolled." : `Active +${formatNum(natalBonusPct, 1)}% resonance.`}`,
                                  `Thời gian ôn dưỡng: ${natalSeasons} mùa · ${natalPaused ? "Đang tạm dừng khi chưa khống chế." : `Đang kích hoạt +${formatNum(natalBonusPct, 1)}% cộng hưởng.`}`,
                                  `温养时长：${natalSeasons} 季 · ${natalPaused ? "未御使时温养暂停。" : `生效中 +${formatNum(natalBonusPct, 1)}% 共鸣加成。`}`,
                                ),
                                natalPaused ? trChar(lang, "Natal Paused", "Tạm Dừng", "暂停") : `+${formatNum(natalBonusPct, 1)}%`,
                              ),
                            })}
                            style={{
                              display: "inline-flex",
                              alignItems: "center",
                              gap: 4,
                              padding: "1px 6px",
                              borderRadius: 3,
                              border: `1px solid ${natalPaused ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)"}`,
                              backgroundColor: "var(--ttd-el-chip-bg)",
                              color: "var(--ttd-gold-tab)",
                              fontSize: "var(--ttd-text-xs)",
                              fontWeight: 700,
                            }}
                          >
                            <img src={natalPaused ? "/assets/icons/ui/badge_warn_brass.png" : "/assets/icons/ui/badge_star_dao.png"} alt="" width={12} height={12} />
                            {natalPaused
                              ? trChar(lang, "Natal Paused", "Bản Mệnh Tạm Dừng", "本命暂停")
                              : trChar(lang, `Natal +${formatNum(natalBonusPct, 1)}%`, `Bản Mệnh +${formatNum(natalBonusPct, 1)}%`, `本命 +${formatNum(natalBonusPct, 1)}%`)}
                          </span>
                        )}
                        {matchHit !== undefined && (
                          <span
                            data-testid={`gear-match-pill-${g.slot}`}
                            style={{
                              display: "inline-flex",
                              alignItems: "center",
                              gap: 4,
                              padding: "1px 6px",
                              borderRadius: 3,
                              border: `1px solid ${matchHit.inactive ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)"}`,
                              backgroundColor: matchHit.inactive ? "var(--ttd-danger-high-bg)" : "var(--ttd-danger-low-bg)",
                              color: matchHit.inactive ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)",
                              fontSize: "var(--ttd-text-xs)",
                              fontWeight: 600,
                            }}
                          >
                            <img src={matchHit.inactive ? "/assets/icons/ui/badge_verdict_no.png" : "/assets/icons/ui/badge_verdict_yes.png"} alt="" width={11} height={11} />
                            {matchHit.inactive
                              ? trChar(lang, "Inactive (0 arts)", "Chưa kích (0 thuật)", "未激活（0 术）")
                              : trChar(lang, `Matches ${matchHit.matched_art_count} arts`, `Khớp ${matchHit.matched_art_count} thuật`, `匹配 ${matchHit.matched_art_count} 术`)}
                          </span>
                        )}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>

            {emptyPaperdollSlots.length > 0 && (
              <div data-testid="empty-gear-slots-grid" style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5, marginTop: 6 }}>
                {emptyPaperdollSlots.map((sp) => {
                  const title = trChar(lang, sp.en, sp.vi, sp.zh);
                  const hint = data.is_player
                    ? trChar(lang, "Empty slot — equip from Inventory", "Ô trống — trang bị trong Hành trang", "空槽 — 前往行囊装备")
                    : trChar(lang, "None", "Trống", "无");
                  const testId = `empty-gear-slot-${sp.key}-${sp.index}`;
                  const inner = (
                    <>
                      <span
                        style={{
                          width: 26,
                          height: 26,
                          flexShrink: 0,
                          borderRadius: 3,
                          border: "1px dashed var(--ttd-sepia-line)",
                          backgroundColor: "var(--ttd-parchment-well)",
                          display: "inline-flex",
                          alignItems: "center",
                          justifyContent: "center",
                        }}
                      >
                        <img src={sp.icon} alt="" width={16} height={16} style={{ objectFit: "contain", opacity: 0.5 }} />
                      </span>
                      <span style={{ display: "flex", flexDirection: "column", minWidth: 0, textAlign: "left" }}>
                        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{title}</span>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {hint}
                        </span>
                      </span>
                    </>
                  );
                  return data.is_player ? (
                    <button
                      key={testId}
                      type="button"
                      data-testid={testId}
                      onClick={() => navigateToWindow("inventory", "", "artifact")}
                      style={{ ...CHAR_TILE_STYLE, borderStyle: "dashed", alignItems: "center", gap: 6, padding: "5px 6px", cursor: "pointer" }}
                    >
                      {inner}
                    </button>
                  ) : (
                    <div key={testId} data-testid={testId} style={{ ...CHAR_TILE_STYLE, borderStyle: "dashed", alignItems: "center", gap: 6, padding: "5px 6px" }}>
                      {inner}
                    </div>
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
              <button type="button" className="ttd-wood-btn" disabled={!data.is_player} onClick={() => openFormationBoard()}>
                {trChar(lang, "Edit", "Mở", "编辑")}
              </button>
            </div>
          </section>
        </div>
      </div>

      <section style={CHAR_INSET_STYLE}>
        <details open={quickEditorOpen} onToggle={(ev) => setQuickEditorOpen(ev.currentTarget.open)}>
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
                style={{ flexShrink: 0, transform: quickEditorOpen ? "rotate(90deg)" : "rotate(0deg)", transition: "transform 140ms ease-out" }}
              >
                <path d="M4 2.5L8 6L4 9.5" fill="none" stroke="currentColor" strokeWidth={1.6} strokeLinecap="round" strokeLinejoin="round" />
              </svg>
              <span>{trChar(lang, "CÔNG PHÁP SLOTS (QUICK EDITOR)", "CÔNG PHÁP (CHỈNH NHANH)", "功法槽位（快捷编辑）")}</span>
            </span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              <span style={{ fontStyle: "italic", fontWeight: 400 }}>
                {quickEditorOpen ? trChar(lang, "Click to collapse", "Nhấn để thu gọn", "点击收起") : trChar(lang, "Click to expand", "Nhấn để mở rộng", "点击展开")}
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
