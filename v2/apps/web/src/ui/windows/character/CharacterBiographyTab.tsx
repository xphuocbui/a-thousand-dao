/**
 * `Biography` tab for the Character Window matching v1 `character_window.gd` (`V07 CHAR-P0-06`):
 * - Identity & Record summary strip.
 * - `LineageTreeCanvas` (moved here from `Fate & life`).
 * - Collapsible `Relationship Ties` section (moved here from `Fate & life`).
 * - Active Manuals summary & honest DTO-gated Life Chapters / Memories / Epitaph notes
 *   (zero fabricated simulated entries when absent from `CharacterView`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties via `character_styles.ts`.
 */

import { useEffect, useMemo, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  EntityLink,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  resolveTieIcon,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { LineageTreeCanvas } from "../../widgets/LineageTreeCanvas.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import { buildLineageGraph } from "./character_lineage.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "./portrait_resolver.js";
import {
  formatAccentedSlug,
  formatCombatRating,
  formatCongPhapSlotLabel,
  iconSocketStyle,
  isCongPhapSlotFilled,
  resolveCongPhapIconUrl,
  resolveTechniqueIconUrl,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export function CharacterBiographyTab({
  data,
  lang,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
}) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const lineage = useMemo(() => buildLineageGraph(data, lang, manifest), [data, lang, manifest]);
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);
  const filledManuals = data.cong_phap.filter(isCongPhapSlotFilled).length;

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-biography-tab" data-person-id={data.person_id}>
      {!data.alive && (
        <section style={CHAR_INSET_STYLE} data-testid="character-epitaph-section">
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "EPITAPH", "BIA MỘ", "墓志铭")}
            </span>
          </div>
          <BrassDivider />
          <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(
              lang,
              `${data.name} passed away at age ${formatNum(data.age, 0)}. Their stone awaits inscription.`,
              `${data.name} viên tịch ở tuổi ${formatNum(data.age, 0)}. Bia ký đang chờ khắc.`,
              `${data.name}于${formatNum(data.age, 0)}岁坐化，碑文待镌。`,
            )}
          </div>
        </section>
      )}

      <section style={CHAR_INSET_STYLE}>
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {trChar(lang, "IDENTITY & RECORD", "THÂN THẾ & HỒ SƠ", "身世与档案")}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-small)" }}>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Name", "Đạo hiệu", "道号")}
            </span>
            <strong>
              {data.name}
              {data.nickname !== null && data.nickname.trim().length > 0 ? ` “${data.nickname.trim()}”` : ""}
            </strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Status", "Trạng thái", "状态")}
            </span>
            <strong style={{ color: data.alive ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>
              {data.alive ? trChar(lang, "Living", "Còn sống", "在世") : trChar(lang, "Deceased", "Đã mất", "已故")}
              {data.is_player ? ` · ${trChar(lang, "Player", "Đạo hữu", "玩家")}` : ""}
            </strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Affiliation", "Môn phái", "所属宗门")}
            </span>
            <span>
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <>
                  <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                  {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank, lang)}` : ""}
                </>
              ) : (
                trChar(lang, "Loose Cultivator", "Tán tu", "散修")
              )}
            </span>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Location", "Chỗ ở hiện tại", "当前位置")}
            </span>
            <strong>{data.location_name ?? trChar(lang, "Wandering", "Du phương", "云游")}</strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Purse", "Linh thạch", "灵石")}
            </span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(data.balance_lt)}</strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Combat Rating", "Chiến lực", "战力评级")}
            </span>
            <strong
              tabIndex={ratingInfo.clamped ? 0 : undefined}
              {...(ratingInfo.clamped
                ? createTooltipTriggerProps({
                    entityKey: `ui:char:bio:rating:${data.person_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:char:bio:rating:${data.person_id}`,
                      trChar(lang, "Combat Rating", "Chiến lực", "战力评级"),
                      trChar(
                        lang,
                        `Clamped from raw value ${formatNum(data.combat_rating ?? 0, 1)}.`,
                        `Giới hạn từ giá trị gốc ${formatNum(data.combat_rating ?? 0, 1)}.`,
                        `由原始值 ${formatNum(data.combat_rating ?? 0, 1)} 截断。`,
                      ),
                    ),
                  })
                : {})}
            >
              {ratingInfo.text}
            </strong>
          </div>
        </div>
      </section>

      <section style={CHAR_INSET_STYLE} data-testid="character-lineage-section">
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ties/kin.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
            {trChar(lang, "FAMILY & SƯ MÔN LINEAGE", "GIA PHẢ & SƯ MÔN", "家族与师门传承")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
            {lineage.nodes.length}
          </span>
        </div>
        <BrassDivider />
        <LineageTreeCanvas
          nodes={lineage.nodes}
          edges={lineage.edges}
          locale={lang}
          height={240}
          nodeMinWidth={168}
          nodeMaxWidth={220}
          onSelectPerson={(personId) => navigateToWindow("character", personId)}
        />
      </section>

      <section style={CHAR_INSET_STYLE} data-testid="character-biography-ties-section">
        <details open={data.ties.length > 0 && data.ties.length <= 8}>
          <summary
            style={{
              ...CHAR_SUBHEAD_STYLE,
              cursor: "pointer",
              listStyle: "none",
              paddingBottom: 2,
            }}
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/win_relationships.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "RELATIONSHIP TIES", "NHÂN DUYÊN", "人际羁绊")}
            </span>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              {data.ties.length}
            </span>
          </summary>
          <div style={{ marginTop: 6, display: "flex", flexDirection: "column", gap: 6 }}>
            <BrassDivider />
            {data.ties.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.", "尚无记录的人际羁绊。")}
              </div>
            ) : (
              <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
                {data.ties.map((tie, idx) => (
                  <div
                    key={`${tie.target_id}-${tie.relation}-${idx}`}
                    tabIndex={0}
                    style={{
                      ...CHAR_TILE_STYLE,
                      alignItems: "center",
                      gap: 7,
                      padding: "5px 7px",
                      fontSize: "var(--ttd-text-small)",
                    }}
                    {...createTooltipTriggerProps({
                      entityKey: tie.target_id,
                      inlineFallback: buildInlineTooltip(
                        tie.target_id,
                        tie.target_name,
                        `${humanizeSlug(tie.relation)} · ${trChar(lang, "Affinity", "Hảo cảm", "好感")}: ${formatNum(tie.score, 0)}`,
                      ),
                    })}
                  >
                    <span style={iconSocketStyle(24)}>
                      <img src={resolveTieIcon(tie.relation)} alt="" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {humanizeSlug(tie.relation)}
                      </div>
                    </div>
                    <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                      {formatNum(tie.score, 0)}
                    </span>
                  </div>
                ))}
              </div>
            )}
          </div>
        </details>
      </section>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
        <section style={CHAR_INSET_STYLE}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span>{trChar(lang, "LIFE CHAPTERS & EVENTS", "BIÊN NIÊN & SỰ KIỆN", "生平纪事")}</span>
          </div>
          <BrassDivider />
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(
              lang,
              "No chronicled life chapters have been inscribed yet.",
              "Chưa có chương hồi biên niên nào được ghi chép.",
              "生平章节尚未载入典册。",
            )}
          </div>
        </section>

        <section style={CHAR_INSET_STYLE}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span>{trChar(lang, "ACTIVE MANUALS (CÔNG PHÁP)", "CÔNG PHÁP ĐANG TU", "主修功法")}</span>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              {filledManuals} / {data.cong_phap.length}
            </span>
          </div>
          <BrassDivider />
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {data.cong_phap.map((slot) => {
              const hasManual = isCongPhapSlotFilled(slot);
              const techIcon = hasManual
                ? resolveTechniqueIconUrl(slot.tech_id, slot.elements, slot.tech_kind)
                : resolveCongPhapIconUrl(slot.elements);
              const manualName = hasManual
                ? slot.name.trim() || humanizeSlug(slot.tech_id ?? "")
                : trChar(lang, "Empty", "Trống", "空槽");
              const slotLabel = formatCongPhapSlotLabel(slot.slot, lang);
              return (
                <div
                  key={slot.slot}
                  tabIndex={0}
                  style={{
                    ...CHAR_TILE_STYLE,
                    alignItems: "center",
                    gap: 8,
                    padding: "4px 6px",
                    fontSize: "var(--ttd-text-compact)",
                  }}
                  {...createTooltipTriggerProps({
                    entityKey: hasManual ? `manual:${slot.tech_id ?? slot.slot}` : `ui:char:bio:cp:${slot.slot}`,
                    inlineFallback: buildInlineTooltip(
                      hasManual ? `manual:${slot.tech_id ?? slot.slot}` : `ui:char:bio:cp:${slot.slot}`,
                      manualName,
                      hasManual
                        ? `${slotLabel} · L${Math.max(1, slot.layer)}${slot.elements.length > 0 ? ` · ${slot.elements.map(formatAccentedSlug).join(", ")}` : ""}`
                        : trChar(lang, "Empty cultivation manual slot.", "Ô công pháp đang trống.", "空置功法槽位。"),
                      slotLabel,
                    ),
                  })}
                >
                  <span style={{ ...iconSocketStyle(26), opacity: hasManual ? 1 : 0.38 }}>
                    <img src={techIcon} alt="" width={24} height={24} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: hasManual ? 700 : 500, color: hasManual ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
                      {manualName}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {slotLabel}
                      {hasManual && slot.elements.length > 0 ? ` · ${slot.elements.map(formatAccentedSlug).join(", ")}` : ""}
                    </div>
                  </div>
                  {hasManual && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                      L{Math.max(1, slot.layer)}
                    </span>
                  )}
                </div>
              );
            })}
          </div>
        </section>
      </div>
    </div>
  );
}
