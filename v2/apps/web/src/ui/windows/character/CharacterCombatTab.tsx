/**
 * `Combat` tab for the Character Window matching v1 `character_window.gd` (`V07 CHAR-P0-06`):
 * - Combat rating summary + `<BuildPreflightStrip />` (with Dead Healing %, strikethrough, positive matches).
 * - Inline `<CharacterCombatFormationSection />` (Foreseen/Ambush preset switcher, inline Formation editor,
 *   4 price tiles, Talisman Pouch, collapsible Guard / Phù Bảo Inspector).
 * - `<CharacterCombatSustainSection />` (Qi regen/burn/dry-at, Cap pills, Damage Layers L1..L5,
 *   Benchmark 24 Fights w/ 95% Wilson CI, Watch Sample Spar & Practice Prep toggle).
 * - `PLAIN ART PRIORITY` strictly bound to `CharacterView.plain_arts`.
 * - Grouped `Offence / Defence / Sustain / Resistances` 4-column Xuan stat tiles with E7
 *   `resolveStatTileOverride` (`apply_stat_tile_override`) and collapsible `Outside Combat` / `Zero Modifiers` drawers.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  getWindowL10n,
  humanizeSlug,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  BuildPreflightStrip,
  resolveStatTileOverride,
  type BreakthroughSoftKneeData,
} from "../../components/BuildPreflightStrip.js";
import {
  buildPreflightBadgeItems,
  extractStatOverridesFromPreflight,
} from "./build_preflight_mapper.js";
import { canMutatePlayerCharacter, useContainerWidth } from "./character_display_helpers.js";
import { buildReorderPlainArtCommand } from "./character_interact_catalog.js";
import { formatStatLabel } from "./portrait_resolver.js";
import {
  findStatTotal,
  formatCombatRating,
  iconSocketStyle,
  partitionCombatStats,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_COMBAT_STAT_TILE_STYLE,
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
} from "./character_styles.js";
import { classifyCombatStatGroup, type CombatGroupId } from "./combat_stat_groups.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import { CharacterCombatFormationSection } from "./CharacterCombatFormationSection.js";
import { CharacterCombatSustainSection } from "./CharacterCombatSustainSection.js";

const GROUP_META: readonly {
  readonly id: CombatGroupId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}[] = [
  { id: "offence", en: "Offence", vi: "Tấn công", zh: "攻伐", icon: "/assets/icons/symbols/sym_atk.png" },
  { id: "defence", en: "Defence", vi: "Phòng ngự", zh: "守御", icon: "/assets/icons/symbols/sym_def.png" },
  { id: "sustain", en: "Sustain & Spirit", vi: "Sinh lực & Tu luyện", zh: "续航与灵蕴", icon: "/assets/icons/symbols/sym_hp.png" },
  { id: "resistances", en: "Resistances", vi: "Kháng tính", zh: "抗性", icon: "/assets/icons/symbols/sym_ward.png" },
];

const LOCALIZED_STAT_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  khi_huyet_max: ["Max Health", "Khí huyết tối đa", "气血上限"],
  hp_cur: ["Current Health", "Khí huyết hiện tại", "当前气血"],
  linh_luc_max: ["Max Spiritual Power", "Linh lực tối đa", "灵力上限"],
  than_thuc: ["Divine Sense", "Thần thức", "神识"],
  than_thuc_max: ["Max Divine Sense", "Thần thức tối đa", "神识上限"],
  cultivation_speed_pct: ["Cultivation Speed", "Tốc độ tu luyện", "修炼速度"],
  tu_vi_rate_season: ["Tu Vi / Season", "Tu vi mỗi mùa", "每季修为"],
  tu_vi_req: ["Layer Requirement", "Tu vi cần đạt", "当前层所需"],
  fire_resist_pct: ["Fire Resist", "Kháng Hỏa", "火系抗性"],
  water_resist_pct: ["Water Resist", "Kháng Thủy", "水系抗性"],
  wood_resist_pct: ["Wood Resist", "Kháng Mộc", "木系抗性"],
  metal_resist_pct: ["Metal Resist", "Kháng Kim", "金系抗性"],
  earth_resist_pct: ["Earth Resist", "Kháng Thổ", "土系抗性"],
  dan_doc: ["Pill Toxicity", "Đan độc", "丹毒"],
  tam_ma: ["Heart Demon", "Tâm ma", "心魔"],
  ngo_tinh: ["Comprehension", "Ngộ tính", "悟性"],
  can_cot: ["Physique", "Căn cốt", "根骨"],
  than_hon: ["Soul Strength", "Thần hồn", "神魂"],
  khi_van: ["Fortune", "Khí vận", "气运"],
  dao_tam: ["Dao Heart", "Đạo tâm", "道心"],
  mi_luc: ["Presence", "Mị lực", "魅力"],
};

function localizeCombatStat(row: CharacterView["stats"][number], lang: UiLang): string {
  const entry = LOCALIZED_STAT_LABELS[row.key.toLowerCase()];
  if (entry !== undefined) return trChar(lang, entry[0], entry[1], entry[2]);
  return formatStatLabel(row.label);
}

function statMedallionIcon(statKey: string): string {
  const k = statKey.toLowerCase();
  if (k.includes("hp") || k.includes("khi_huyet")) return "/assets/icons/symbols/sym_hp.png";
  if (k.includes("linh_luc") || k.includes("qi")) return "/assets/icons/symbols/sym_qi.png";
  if (k.includes("than_thuc") || k.includes("sense")) return "/assets/icons/symbols/sym_than_thuc.png";
  if (k.includes("cult") || k.includes("tu_vi")) return "/assets/icons/hud/res_cultivation.png";
  if (k.includes("dan_doc") || k.includes("toxic")) return "/assets/icons/symbols/sym_dan_doc.png";
  if (k.includes("tam_ma") || k.includes("demon")) return "/assets/icons/symbols/sym_heart_demon.png";
  if (k.includes("crit")) return "/assets/icons/symbols/sym_crit.png";
  if (k.includes("pierce") || /(^|_)pen/.test(k)) return "/assets/icons/symbols/sym_penetration.png";
  if (k.includes("dodge") || k.includes("evad")) return "/assets/icons/symbols/sym_dodge.png";
  if (k.includes("speed")) return "/assets/icons/symbols/sym_speed.png";
  if (k.includes("regen") || k.includes("heal")) return "/assets/icons/symbols/sym_regen.png";
  if (k.includes("resist") || k.includes("ward")) return "/assets/icons/symbols/sym_ward.png";
  if (k.includes("def") || k.includes("armor") || k.includes("guard") || k.includes("shield") || k.includes("block")) return "/assets/icons/symbols/sym_def.png";
  if (k.includes("attack") || k.includes("atk") || k.includes("dmg") || k.includes("damage") || k.includes("bleed")) return "/assets/icons/symbols/sym_atk.png";
  return "/assets/icons/symbols/sym_dao_mark.png";
}

function lookupOverrideKey(statKey: string): string {
  const k = statKey.toLowerCase();
  if (k === "block" || k === "block_rating") return "block";
  if (k === "crit" || k === "crit_chance") return "crit";
  if (k === "ward_pts" || k === "ward_layer" || k === "ward_strength") return "ward_pts";
  if (k === "evade" || k === "dodge") return "evade";
  if (k === "body_shield") return "body_shield";
  if (k === "hregen" || k === "healing_taken") return "hregen";
  return k;
}

export function CharacterCombatTab({
  data,
  lang,
  locked = false,
  observerMode = false,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly observerMode?: boolean;
}) {
  const canMutate = canMutatePlayerCharacter(data, observerMode);
  const rootRef = useRef<HTMLDivElement | null>(null);
  const containerWidth = useContainerWidth(rootRef);
  const statGridCols = containerWidth > 0 && containerWidth < 560 ? 2 : containerWidth > 0 && containerWidth < 760 ? 3 : 4;
  const { groupedActive, activeCombat, activeOther, zeroStats, combatTotal } = useMemo(() => {
    const { active, zero } = partitionCombatStats(data.stats);
    const groups = new Map<CombatGroupId, CharacterView["stats"][number][]>(GROUP_META.map((m) => [m.id, []]));
    const other: CharacterView["stats"][number][] = [];
    for (const row of active) {
      const grp = classifyCombatStatGroup(row.key);
      (grp === null ? other : groups.get(grp))?.push(row);
    }
    return {
      groupedActive: groups,
      activeCombat: GROUP_META.flatMap((m) => groups.get(m.id) ?? []),
      activeOther: other,
      zeroStats: zero,
      combatTotal: data.stats.filter((row) => classifyCombatStatGroup(row.key) !== null).length,
    };
  }, [data.stats]);
  const [expandedStat, setExpandedStat] = useState<string | null>(activeCombat[0]?.key ?? null);
  const [reorderBusy, setReorderBusy] = useState(false);
  const [reorderStatus, setReorderStatus] = useState<WindowCommandResult | null>(null);

  useEffect(() => {
    setExpandedStat(activeCombat[0]?.key ?? null);
    setReorderStatus(null);
  }, [data.person_id]);

  const overrideMap = useMemo(() => extractStatOverridesFromPreflight(data.preflight), [data.preflight]);

  const renderStatTile = (row: CharacterView["stats"][number]) => {
    const isOpen = expandedStat === row.key;
    const isPct = row.unit === "pct";
    const pctFill = isPct ? Math.max(0, Math.min(100, Math.abs(row.total))) : 0;
    const labelText = localizeCombatStat(row, lang);
    const valText = `${formatNum(row.total, 2)}${isPct ? "%" : ""}`;
    const rawOverride = overrideMap.get(lookupOverrideKey(row.key));
    const overrideUi = rawOverride !== undefined
      ? resolveStatTileOverride(rawOverride, valText, labelText, lang)
      : null;

    return (
      <button
        key={row.key}
        type="button"
        data-testid={`stat-row-${row.key}`}
        data-overridden={overrideUi !== null ? "true" : undefined}
        aria-expanded={isOpen}
        onClick={() => setExpandedStat(isOpen ? null : row.key)}
        {...createTooltipTriggerProps({
          entityKey: `ui:char:stat:${row.key}`,
          inlineFallback: {
            key: `ui:char:stat:${row.key}`,
            title: overrideUi?.tooltipTitle ?? labelText,
            subtitle: overrideUi?.tooltipSubtitle ?? valText,
            body_markup:
              overrideUi?.tooltipBody ??
              trChar(lang, "Click to toggle detailed breakdown.", "Nhấn để xem chi tiết cấu thành.", "点击展开详细构成。"),
            breakdown: row.breakdown ?? null,
            wiki_slug: null,
          },
        })}
        style={{
          ...CHAR_COMBAT_STAT_TILE_STYLE,
          borderColor:
            overrideUi !== null
              ? overrideUi.borderColor
              : isOpen
                ? "var(--ttd-brass-bright)"
                : "var(--ttd-parchment-border)",
          backgroundColor:
            overrideUi !== null
              ? overrideUi.bgColor
              : isOpen
                ? "var(--ttd-parchment-light)"
                : "var(--ttd-row-paper-sel)",
        }}
      >
        <span style={iconSocketStyle(24)}>
          <img src={statMedallionIcon(row.key)} alt="" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
            {labelText}
          </span>
          <span
            style={{
              fontSize: "var(--ttd-text-small)",
              fontWeight: 700,
              color: overrideUi !== null ? overrideUi.inkColor : "var(--ttd-ink-dark)",
              fontVariantNumeric: "tabular-nums",
              lineHeight: 1.1,
            }}
          >
            {overrideUi !== null ? overrideUi.valueText : valText}
          </span>
          {overrideUi !== null && (
            <span style={{ fontSize: "var(--ttd-text-xs)", color: overrideUi.inkColor, lineHeight: 1.1 }}>
              {overrideUi.noteText}
            </span>
          )}
          {isPct && overrideUi === null && (
            <div style={{ height: 3, width: "100%", borderRadius: 1, backgroundColor: "var(--ttd-parchment-recess)", overflow: "hidden" }}>
              <div
                style={{
                  width: `${pctFill}%`,
                  height: "100%",
                  backgroundColor: row.total >= 0 ? "var(--ttd-brass-bright)" : "var(--ttd-delta-neg)",
                }}
              />
            </div>
          )}
        </div>
      </button>
    );
  };

  const renderExpandedBreakdown = (rows: readonly CharacterView["stats"][number][]) => {
    const row = rows.find((r) => r.key === expandedStat);
    if (row === undefined) return null;
    return (
      <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "6px 8px" }}>
        <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
          {localizeCombatStat(row, lang)} — {formatNum(row.total, 2)}{row.unit === "pct" ? "%" : ""}
        </div>
        <BreakdownTable breakdown={row.breakdown} l10n={getWindowL10n()} />
      </div>
    );
  };

  const renderStatDrawer = (testId: string, title: string, rows: readonly CharacterView["stats"][number][]) => (
    <details style={{ marginTop: 4 }} data-testid={testId}>
      <summary style={{ cursor: "pointer", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontWeight: 600, padding: "4px 2px" }}>
        {title}
      </summary>
      <div style={{ display: "grid", gridTemplateColumns: `repeat(${statGridCols}, minmax(0, 1fr))`, gap: 5, margin: "4px 0" }}>
        {rows.map(renderStatTile)}
      </div>
      {renderExpandedBreakdown(rows)}
    </details>
  );

  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);
  const healingPct =
    (typeof data.preflight?.healing_pct === "number" && Number.isFinite(data.preflight.healing_pct)
      ? data.preflight.healing_pct
      : null) ?? findStatTotal(data, "healing_pct");
  const btExtrasRaw = data.preflight?.breakthrough_extras ?? null;
  const breakthroughExtras: BreakthroughSoftKneeData | null =
    btExtrasRaw !== null
      ? {
          rawExtrasPp: btExtrasRaw.raw_extras_pp,
          effectiveExtrasPp: btExtrasRaw.effective_extras_pp,
          softKneePp: btExtrasRaw.soft_knee_pp,
          ceilingPp: btExtrasRaw.ceiling_pp,
          overflowPp: btExtrasRaw.overflow_pp,
          backlashMitigationFrac: btExtrasRaw.backlash_mitigation_frac,
        }
      : null;
  const preflightItems = useMemo(
    () => (data.preflight != null ? buildPreflightBadgeItems(data.preflight, lang, { healingPct }) : []),
    [data.preflight, healingPct, lang],
  );
  const plainArts = useMemo(() => {
    const seen = new Set<string>();
    const out: Array<{ readonly id: string; readonly name: string }> = [];
    for (const row of data.plain_arts) {
      const aid = row.art_id.trim();
      if (aid.length === 0 || seen.has(aid)) continue;
      seen.add(aid);
      out.push({ id: aid, name: row.name.trim() || humanizeSlug(aid) });
    }
    return out;
  }, [data.plain_arts]);

  const handleReorderPlainArt = async (artId: string, nextIdx: number): Promise<void> => {
    if (!canMutate || locked || reorderBusy) return;
    setReorderBusy(true);
    setReorderStatus(null);
    const res = await dispatchWindowCommand(buildReorderPlainArtCommand(artId, nextIdx));
    setReorderBusy(false);
    setReorderStatus(res);
  };

  return (
    <div ref={rootRef} style={CHAR_GROUND_STYLE} data-testid="character-combat-tab">
      <section style={CHAR_INSET_STYLE}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <span style={iconSocketStyle(38)}>
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={30} height={30} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
                {trChar(lang, "Combat Rating", "Chiến lực", "战力评级")}
              </div>
              <div
                style={{
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-heading)",
                  fontWeight: 700,
                  color: "var(--ttd-ink-dark)",
                  fontVariantNumeric: "tabular-nums",
                  lineHeight: 1.1,
                }}
              >
                {ratingInfo.text}
              </div>
            </div>
          </div>
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {data.formation.diagram_name} · {data.formation.slotted_arts} {trChar(lang, "slotted", "đã khảm", "已嵌")}
          </span>
        </div>
      </section>

      {data.preflight != null && (
        <BuildPreflightStrip
          items={preflightItems}
          lang={lang}
          breakthroughExtras={breakthroughExtras}
          testId="character-build-preflight"
        />
      )}

      <CharacterCombatFormationSection
        data={data}
        lang={lang}
        locked={locked}
        observerMode={observerMode}
      />

      <CharacterCombatSustainSection data={data} lang={lang} locked={locked || !canMutate} />

      {canMutate && (
        <section style={CHAR_INSET_STYLE} data-testid="character-plain-arts-section">
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/symbols/sym_formation.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "PLAIN ART PRIORITY", "THỨ TỰ PHÁP THUẬT", "术法施放顺序")}
            </span>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              {plainArts.length}
            </span>
          </div>
          <BrassDivider />
          {reorderStatus !== null && (
            <div style={reorderStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={reorderStatus.ok ? "status" : "alert"}>
              {reorderStatus.ok ? reorderStatus.message : formatUserCommandError(reorderStatus, lang)}
            </div>
          )}
          {plainArts.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              {trChar(
                lang,
                "No plain arts slotted yet. Learn manuals or slot arts in the Formation Board to configure casting order.",
                "Chưa có pháp thuật. Hãy lĩnh ngộ bí tịch hoặc khảm thuật trong Trận Đồ để sắp xếp thứ tự.",
                "尚未嵌入术法。请领悟功法或在阵盘中配置施放顺序。",
              )}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {plainArts.map((art, idx) => (
                <div
                  key={art.id}
                  style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "4px 7px", fontSize: "var(--ttd-text-small)" }}
                >
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
                    <span style={iconSocketStyle(22)}>
                      <img src="/assets/icons/symbols/sym_formation.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                    </span>
                    <span style={{ fontWeight: 600 }}>{idx + 1}. {art.name}</span>
                  </span>
                  <div style={{ display: "flex", gap: 4 }}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      style={{ minWidth: 32, minHeight: 32 }}
                      disabled={locked || reorderBusy || idx === 0}
                      aria-label={`Move ${art.name} up`}
                      data-testid={`btn-reorder-plain-art-up-${art.id}`}
                      onClick={() => void handleReorderPlainArt(art.id, idx - 1)}
                    >
                      ↑
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      style={{ minWidth: 32, minHeight: 32 }}
                      disabled={locked || reorderBusy || idx === plainArts.length - 1}
                      aria-label={`Move ${art.name} down`}
                      data-testid={`btn-reorder-plain-art-down-${art.id}`}
                      onClick={() => void handleReorderPlainArt(art.id, idx + 1)}
                    >
                      ↓
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>
      )}

      <section style={CHAR_INSET_STYLE}>
        <div style={CHAR_SUBHEAD_STYLE}>
          <span>{trChar(lang, "Combat Stats", "Chỉ số chiến đấu", "斗法属性")}</span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
            {activeCombat.length}/{combatTotal}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {GROUP_META.map((grp) => {
            const rows = groupedActive.get(grp.id) ?? [];
            if (rows.length === 0) return null;
            return (
              <div key={grp.id} data-testid={`combat-group-${grp.id}`} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                <div style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-muted)" }}>
                  <img src={grp.icon} alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                  <span>{trChar(lang, grp.en, grp.vi, grp.zh)}</span>
                </div>
                <div style={{ display: "grid", gridTemplateColumns: `repeat(${statGridCols}, minmax(0, 1fr))`, gap: 5 }}>
                  {rows.map(renderStatTile)}
                </div>
                {renderExpandedBreakdown(rows)}
              </div>
            );
          })}
        </div>
        {activeOther.length > 0 &&
          renderStatDrawer(
            "character-other-stats",
            trChar(lang, `Outside Combat (${activeOther.length})`, `Ngoài Chiến Đấu (${activeOther.length})`, `非斗法属性 (${activeOther.length})`),
            activeOther,
          )}
        {zeroStats.length > 0 &&
          renderStatDrawer(
            "character-zero-modifiers",
            trChar(lang, `Zero Modifiers (${zeroStats.length})`, `Chỉ Số Bằng 0 (${zeroStats.length})`, `零值修正 (${zeroStats.length})`),
            zeroStats,
          )}
      </section>
    </div>
  );
}
