/**
 * Left-column T3 browsable talisman pattern card list (`37%` column on Draw tab, `V10` T-03).
 *
 * Groups patterns under brass-filigree section headers (`SLOTTED COMBAT`, `FIGHT PREPARATION`,
 * `WORLD UTILITY`, `PHÙ BẢO SEALS`) with `56x56` dark-socketed painted icons, dark wood name
 * plaques, element chips, descriptions from read-only `crafting_talismans.json`, and
 * `Selected` / `Select` / `Locked` wood buttons.
 */

import type { TalismanPatternDto } from "@ttd/bridge-types";
import {
  InlineSymbol,
  NOTICE_STYLE,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  TALISMAN_SOCKET_STYLE,
  formatTalismanElementLabel,
  formatTalismanRangeLabel,
  resolveTalismanIcon,
  type TalismanCatalogMeta,
  type TalismanCategoryChipId,
} from "./talisman_helpers.js";
import { fold } from "../../../l10n/text_norm.js";

export interface TalismanPatternListPaneProps {
  readonly patterns: readonly TalismanPatternDto[];
  readonly catalogMeta: ReadonlyMap<string, TalismanCatalogMeta>;
  readonly ownedCountByPattern: ReadonlyMap<string, number>;
  readonly playerRealmIndex: number;
  readonly selectedPatternId: string;
  readonly categoryFilter: TalismanCategoryChipId;
  readonly searchFolded: string;
  readonly onSelectPattern: (id: string) => void;
  readonly lang: UiLang;
}

type GroupKey = "slotted_combat" | "fight_prep" | "world_utility" | "phu_bao";

function classifyPattern(
  pat: TalismanPatternDto,
  meta: TalismanCatalogMeta | undefined,
): GroupKey {
  if (pat.is_phu_bao) return "phu_bao";
  const raw = (meta?.category ?? "").trim().toLowerCase();
  if (raw === "slotted_combat") return "slotted_combat";
  if (raw === "fight_prep") return "fight_prep";
  if (raw === "world_utility") return "world_utility";
  return pat.is_combat_slottable ? "slotted_combat" : "world_utility";
}

const GROUP_ORDER: ReadonlyArray<{
  readonly key: GroupKey;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { key: "slotted_combat", en: "Slotted Combat", vi: "Chiến Phù Đeo Thắt Lưng", zh: "战斗槽位符箓" },
  { key: "fight_prep", en: "Fight Preparation", vi: "Phù Chuẩn Bị Giao Chiến", zh: "战前准备符箓" },
  { key: "world_utility", en: "World Utility", vi: "Phù Hành Tẩu Thế Gian", zh: "世间奇用符箓" },
  { key: "phu_bao", en: "Phù Bảo Seals", vi: "Phong Ấn Phù Bảo", zh: "符宝封印" },
];

/** Renders grouped browsable talisman pattern cards filling the 37% T3 left column. */
export function TalismanPatternListPane({
  patterns,
  catalogMeta,
  ownedCountByPattern,
  playerRealmIndex,
  selectedPatternId,
  categoryFilter,
  searchFolded,
  onSelectPattern,
  lang,
}: TalismanPatternListPaneProps) {
  const useCb = isDocumentColorblind();
  const realmIdx = Math.max(0, Math.trunc(playerRealmIndex));

  const filtered = patterns.filter((pat) => {
    const meta = catalogMeta.get(pat.pattern_id);
    const group = classifyPattern(pat, meta);
    if (categoryFilter !== "all" && group !== categoryFilter) {
      return false;
    }
    if (searchFolded.length === 0) return true;
    const hay = fold(`${pat.name} ${pat.pattern_id} ${pat.element} ${meta?.desc ?? ""}`);
    return hay.includes(searchFolded);
  });

  if (filtered.length === 0) {
    return (
      <section style={PANEL_SECTION_STYLE} data-testid="talisman-t3-pattern-list">
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No talisman patterns match your filter.", "Không có phù đồ nào khớp bộ lọc.", "没有符合筛选条件的符图。")}
        </div>
      </section>
    );
  }

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 10,
        minWidth: 0,
        maxHeight: 620,
        overflowY: "auto",
        paddingRight: 2,
      }}
      data-testid="talisman-t3-pattern-list"
    >
      {GROUP_ORDER.map((grp) => {
        const groupItems = filtered.filter((p) => classifyPattern(p, catalogMeta.get(p.pattern_id)) === grp.key);
        if (groupItems.length === 0) return null;
        return (
          <section key={grp.key} style={PANEL_SECTION_STYLE}>
            <h3
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-small)",
                fontWeight: 700,
                textTransform: "uppercase",
                letterSpacing: "0.06em",
                color: "var(--ttd-ink-gilt)",
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
              }}
            >
              <span>{uiText(lang, grp.en, grp.vi, grp.zh)}</span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{groupItems.length}</span>
            </h3>
            <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

            <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
              {groupItems.map((pat) => {
                const isSelected = pat.pattern_id === selectedPatternId;
                const meta = catalogMeta.get(pat.pattern_id);
                const ownedQty = ownedCountByPattern.get(pat.pattern_id) ?? 0;
                const tierText = formatTalismanRangeLabel(pat.is_scaled, pat.tier, pat.max_tier, realmIdx);
                const elemText = formatTalismanElementLabel(pat.element, lang);
                const cardTip = createTooltipTriggerProps({
                  entityKey: `ui:talisman:pattern:${pat.pattern_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:talisman:pattern:${pat.pattern_id}`,
                    `${pat.name} (${tierText})`,
                    `${elemText} · ${meta?.desc ?? uiText(lang, "Talisman inscription pattern.", "Phù đồ chế phù.", "符箓绘制图谱。")}`,
                  ),
                });
                return (
                  <article
                    key={pat.pattern_id}
                    data-testid={`talisman-t3-card-${pat.pattern_id}`}
                    tabIndex={0}
                    {...cardTip}
                    style={{
                      display: "flex",
                      alignItems: "flex-start",
                      gap: 10,
                      padding: "8px 9px",
                      borderRadius: 2,
                      border: isSelected
                        ? "2px solid var(--ttd-brass-bright)"
                        : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: isSelected
                        ? "var(--ttd-row-paper-sel)"
                        : "var(--ttd-parchment-base)",
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    <div style={{ ...TALISMAN_SOCKET_STYLE, width: 56, height: 56 }}>
                      <img
                        src={resolveTalismanIcon(pat.pattern_id, pat.is_phu_bao, pat.element)}
                        alt={pat.name}
                        width={46}
                        height={46}
                        decoding="sync"
                        style={{ objectFit: "contain" }}
                      />
                    </div>

                    <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                        <span
                          style={{
                            padding: "1px 7px",
                            borderRadius: 2,
                            backgroundColor: "var(--ttd-lacquer-header)",
                            border: "1px solid var(--ttd-brass-dim)",
                            color: "var(--ttd-gold-text)",
                            fontSize: "var(--ttd-text-compact)",
                            fontWeight: 700,
                          }}
                        >
                          {pat.name}
                        </span>
                        <span
                          style={{
                            display: "inline-flex",
                            alignItems: "center",
                            gap: 4,
                            padding: "1px 6px",
                            borderRadius: 2,
                            backgroundColor: "var(--ttd-meter-trough)",
                            color: "var(--ttd-gold-text)",
                            fontSize: "var(--ttd-text-xs)",
                          }}
                        >
                          {pat.element.trim().length > 0 ? (
                            <img src={resolveElementIcon(pat.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                          ) : (
                            <InlineSymbol id="bullet_seal" size={14} />
                          )}
                          {elemText}
                        </span>
                      </div>

                      {meta !== undefined && meta.desc.length > 0 && (
                        <p
                          style={{
                            margin: 0,
                            fontSize: "var(--ttd-text-xs)",
                            color: "var(--ttd-ink-muted)",
                            lineHeight: 1.35,
                            whiteSpace: "normal",
                            overflowWrap: "break-word",
                          }}
                        >
                          {meta.desc}
                        </p>
                      )}

                      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, marginTop: 2 }}>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                          {tierText} · {uiText(lang, `Owned ${ownedQty}`, `Đang giữ ${ownedQty}`, `持有 ${ownedQty}`)}
                        </span>
                        <button
                          type="button"
                          className={isSelected ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                          style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                          onClick={() => onSelectPattern(pat.pattern_id)}
                        >
                          {!pat.known
                            ? uiText(lang, "Locked", "Khóa", "未解锁")
                            : isSelected
                              ? uiText(lang, "Selected", "Đang chọn", "已选")
                              : uiText(lang, "Select", "Chọn", "选择")}
                        </button>
                      </div>
                    </div>
                  </article>
                );
              })}
            </div>
          </section>
        );
      })}
    </div>
  );
}
