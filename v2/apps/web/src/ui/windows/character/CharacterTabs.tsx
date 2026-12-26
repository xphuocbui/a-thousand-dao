/**
 * Secondary warm-parchment tabs for the Character Window:
 * Biography, Combat (8-Phase Stat Sheet + BreakdownTable), Equipment, and Fate & life.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE, PANEL_KPI_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { LineageTreeCanvas } from "../../widgets/LineageTreeCanvas.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatUserCommandError,
  getWindowL10n,
  humanizeSlug,
  navigateToWindow,
  resolveTieIcon,
  tLabel,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import { CharacterCongPhapEditor } from "./CharacterCongPhapEditor.js";
import { buildReorderPlainArtCommand } from "./character_interact_catalog.js";
import { buildLineageGraph } from "./character_lineage.js";
import {
  formatStatLabel,
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "./portrait_resolver.js";
import {
  PARCHMENT_SUBHEAD_STYLE,
  formatCharRealm,
  formatCombatRating,
  iconSocketStyle,
  openFormationBoard,
  realmIconUrl,
  resolveCongPhapIconUrl,
  resolveGearIconUrl,
  trChar,
} from "./character_helpers.js";

export function CharacterBiographyTab({ data, lang }: { readonly data: CharacterView; readonly lang: UiLang }) {
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-biography-tab" data-person-id={data.person_id}>
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} />
            {trChar(lang, "IDENTITY & RECORD", "THÂN THẾ & HỒ SƠ", "身世与档案")}
          </span>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Name", "Đạo hiệu", "道号")}
            </span>
            <strong title={data.person_id}>{data.name}{data.nickname !== null ? ` “${data.nickname}”` : ""}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Status", "Trạng thái", "状态")}
            </span>
            <strong style={{ color: data.alive ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>
              {data.alive ? trChar(lang, "Living", "Còn sống", "在世") : trChar(lang, "Deceased", "Đã mất", "已故")}
              {data.is_player ? ` · ${trChar(lang, "Player", "Đạo hữu", "玩家")}` : ""}
            </strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Affiliation", "Môn phái", "所属宗门")}
            </span>
            <span>
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <>
                  <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                  {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank)}` : ""}
                </>
              ) : (
                trChar(lang, "Loose Cultivator", "Tán tu", "散修")
              )}
            </span>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Location", "Chỗ ở hiện tại", "当前位置")}
            </span>
            <strong>{data.location_name ?? trChar(lang, "Wandering", "Du phương", "云游")}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Purse", "Linh thạch", "灵石")}
            </span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(data.balance_lt)}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {trChar(lang, "Combat Rating", "Chiến lực T-1", "战力评级")}
            </span>
            <strong title={ratingInfo.clamped ? `Clamped from ${formatNum(data.combat_rating ?? 0, 1)}` : undefined}>
              {ratingInfo.text}
            </strong>
          </div>
        </div>
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span>{trChar(lang, "ACTIVE MANUALS (CÔNG PHÁP)", "CÔNG PHÁP ĐANG TU", "主修功法")}</span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.cong_phap.length}</span>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          {data.cong_phap.map((slot) => (
            <div
              key={slot.slot}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "5px 7px",
                borderRadius: 3,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span style={iconSocketStyle(28)}>
                <img src={resolveCongPhapIconUrl(slot.elements)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                  {slot.name.trim() || (slot.tech_id ? humanizeSlug(slot.tech_id) : trChar(lang, "Empty", "Trống", "空"))}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {humanizeSlug(slot.slot)}
                  {slot.elements.length > 0 ? ` · ${slot.elements.join(", ")}` : ""}
                </div>
              </div>
              <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>L{slot.layer}</span>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}

export function CharacterCombatTab({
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
  const [expandedStat, setExpandedStat] = useState<string | null>(
    data.stats.length > 0 ? (data.stats[0]?.key ?? null) : null,
  );
  const [reorderBusy, setReorderBusy] = useState(false);
  const [reorderStatus, setReorderStatus] = useState<WindowCommandResult | null>(null);
  useEffect(() => {
    setExpandedStat(data.stats.length > 0 ? (data.stats[0]?.key ?? null) : null);
    setReorderStatus(null);
  }, [data.person_id]);
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);
  const plainArts = useMemo(() => {
    const raw = data.known_manuals.length > 0 ? data.known_manuals : data.cong_phap;
    const seen = new Set<string>();
    const out: Array<{ readonly id: string; readonly name: string }> = [];
    for (const row of raw) {
      const tid = (row.tech_id ?? "").trim();
      if (tid.length === 0 || seen.has(tid)) continue;
      seen.add(tid);
      out.push({ id: tid, name: row.name.trim() || humanizeSlug(tid) });
    }
    return out;
  }, [data.cong_phap, data.known_manuals]);

  const handleReorderPlainArt = async (artId: string, nextIdx: number): Promise<void> => {
    if (locked || reorderBusy) return;
    setReorderBusy(true);
    setReorderStatus(null);
    const res = await dispatchWindowCommand(buildReorderPlainArtCommand(artId, nextIdx));
    setReorderBusy(false);
    setReorderStatus(res);
    if (res.ok) onRefetch?.();
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-combat-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(34)}>
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
                {trChar(lang, "Combat Rating (T-1)", "Chiến lực (T-1)", "战力评级 (T-1)")}
              </div>
              <div
                style={{ fontSize: "var(--ttd-text-heading)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}
                title={ratingInfo.clamped ? `Clamped from ${formatNum(data.combat_rating ?? 0, 1)}` : undefined}
              >
                {ratingInfo.text}
              </div>
            </div>
          </div>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            disabled={!data.is_player}
            title={!data.is_player ? trChar(lang, "Open your own character sheet to edit formation.", "Mở hồ sơ của bạn để chỉnh trận đồ.", "请打开本人档案编辑阵盘。") : undefined}
            data-testid="btn-character-formation"
            onClick={() => openFormationBoard()}
          >
            {trChar(lang, "Formation Board", "Trận Đồ", "阵盘")} ({data.formation.slotted_arts})
          </button>
        </div>
      </section>

      {data.is_player && plainArts.length > 0 && (
        <section style={PANEL_SECTION_STYLE} data-testid="character-plain-arts-section">
          <div style={PARCHMENT_SUBHEAD_STYLE}>
            <span>{trChar(lang, "PLAIN ART PRIORITY", "THỨ TỰ PHÁP THUẬT", "术法施放顺序")}</span>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{plainArts.length}</span>
          </div>
          {reorderStatus !== null && (
            <div style={reorderStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={reorderStatus.ok ? "status" : "alert"}>
              {reorderStatus.ok ? reorderStatus.message : formatUserCommandError(reorderStatus, lang)}
            </div>
          )}
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {plainArts.map((art, idx) => (
              <div
                key={art.id}
                style={{
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  gap: 6,
                  padding: "4px 7px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: "var(--ttd-text-compact)",
                }}
              >
                <span>{idx + 1}. {art.name}</span>
                <div style={{ display: "flex", gap: 4 }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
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
        </section>
      )}

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span>{tLabel("ui.character.stats", "8-Phase Stat Sheet", "Bảng Chỉ Số 8 Pha")}</span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.stats.length}</span>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          {data.stats.map((row) => {
            const isOpen = expandedStat === row.key;
            return (
              <div
                key={row.key}
                style={{
                  border: "1px solid var(--ttd-parchment-border)",
                  borderRadius: 3,
                  backgroundColor: isOpen ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
                  padding: "4px 7px",
                }}
              >
                <button
                  type="button"
                  style={{
                    width: "100%",
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    border: "none",
                    background: "transparent",
                    padding: 0,
                    color: "var(--ttd-ink-dark)",
                    fontFamily: "inherit",
                    fontSize: "var(--ttd-text-compact)",
                    fontWeight: 600,
                    cursor: "pointer",
                  }}
                  data-testid={`stat-row-${row.key}`}
                  onClick={() => setExpandedStat(isOpen ? null : row.key)}
                >
                  <span>{formatStatLabel(row.label)}</span>
                  <span style={{ color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatNum(row.total, 2)}
                    {row.unit === "pct" ? "%" : ""} {isOpen ? "▾" : "▸"}
                  </span>
                </button>
                {isOpen && (
                  <div style={{ marginTop: 4, borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 4 }}>
                    <BreakdownTable breakdown={row.breakdown} l10n={getWindowL10n()} />
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </section>
    </div>
  );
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
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-equipment-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_inventory.png" alt="" width={14} height={14} />
            {trChar(lang, "EQUIPPED GEAR", "PHÁP BẢO ĐANG DÙNG", "已装备法宝")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.gear.length}</span>
        </div>
        {data.gear.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "No equipped artifacts.", "Chưa trang bị pháp bảo.", "尚未装备法宝。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {data.gear.map((g, idx) => (
              <div
                key={`${g.slot}:${g.item_id ?? idx}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 7,
                  padding: "5px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-recess)",
                  fontSize: "var(--ttd-text-compact)",
                }}
              >
                <span style={iconSocketStyle(28)}>
                  <img src={resolveGearIconUrl(g.slot, g.item_name)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {g.item_name ?? trChar(lang, "Empty", "Trống", "空")}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {humanizeSlug(g.slot)} · G{g.grade}
                  </div>
                </div>
              </div>
            ))}
          </div>
        )}
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span>{trChar(lang, "CÔNG PHÁP SLOTS", "CÔNG PHÁP", "功法槽位")}</span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.cong_phap.length}</span>
        </div>
        <CharacterCongPhapEditor
          data={data}
          lang={lang}
          locked={locked}
          {...(onRefetch !== undefined ? { onRefetch } : {})}
        />
      </section>

      <section style={PANEL_CARD_STYLE}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(32)}>
              <img src="/assets/icons/items/diagram_manual.png" alt="" width={26} height={26} style={{ objectFit: "contain" }} />
            </span>
            <div>
              <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {trChar(lang, "Active Formation", "Trận Đồ Hiện Tại", "当前阵图")}: {data.formation.diagram_name}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {data.formation.slotted_arts} {trChar(lang, "slotted arts", "pháp thuật đã khảm", "已嵌法术")}
              </div>
            </div>
          </div>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            disabled={!data.is_player}
            onClick={() => openFormationBoard()}
          >
            {trChar(lang, "Edit", "Mở", "编辑")}
          </button>
        </div>
      </section>
    </div>
  );
}

export function CharacterFateTab({ data, lang }: { readonly data: CharacterView; readonly lang: UiLang }) {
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
  const lifePct = data.lifespan_max > 0 ? Math.max(0, Math.min(100, (data.age / data.lifespan_max) * 100)) : 0;
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-fate-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/hud/res_lifespan.png" alt="" width={14} height={14} />
            {trChar(lang, "LIFESPAN & REALM PATH", "THỌ NGUYÊN & CẢNH GIỚI", "寿元与境界")}
          </span>
        </div>
        <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
          {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)} {trChar(lang, "years", "năm", "年")} ({Math.max(0, Math.round(data.lifespan_max - data.age))}y {trChar(lang, "left", "còn lại", "剩余")})
        </div>
        <div style={{ height: 9, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-lacquer-deep)", overflow: "hidden" }}>
          <div style={{ width: `${lifePct}%`, height: "100%", backgroundColor: lifePct > 80 ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)" }} />
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(5, minmax(0, 1fr))", gap: 4, marginTop: 4 }}>
          {[0, 1, 2, 3, 4].map((idx) => {
            const current = idx === data.realm_index;
            const passed = idx < data.realm_index;
            return (
              <div
                key={idx}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  gap: 2,
                  padding: "4px 2px",
                  borderRadius: 3,
                  border: current ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                  backgroundColor: current ? "var(--ttd-tab-active-bg)" : passed ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-recess)",
                  color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                  fontSize: "var(--ttd-text-xs)",
                  textAlign: "center",
                }}
              >
                <img src={realmIconUrl(idx)} alt="" width={20} height={20} style={{ objectFit: "contain", opacity: passed || current ? 1 : 0.45 }} />
                <span style={{ fontWeight: current ? 700 : 500, lineHeight: 1.1 }}>{formatCharRealm(idx, lang)}</span>
              </div>
            );
          })}
        </div>
      </section>

      <section style={PANEL_SECTION_STYLE} data-testid="character-lineage-section">
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ties/kin.png" alt="" width={14} height={14} />
            {trChar(lang, "FAMILY & SƯ MÔN LINEAGE", "GIA PHẢ & SƯ MÔN", "家族与师门传承")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{lineage.nodes.length}</span>
        </div>
        <LineageTreeCanvas
          nodes={lineage.nodes}
          edges={lineage.edges}
          locale={lang}
          height={250}
          onSelectPerson={(personId) => navigateToWindow("character", personId)}
        />
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_relationships.png" alt="" width={14} height={14} />
            {trChar(lang, "RELATIONSHIP TIES", "NHÂN DUYÊN", "人际羁绊")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.ties.length}</span>
        </div>
        {data.ties.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.", "尚无记录的人际羁绊。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {data.ties.map((tie, idx) => (
              <div
                key={`${tie.target_id}-${tie.relation}-${idx}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 7,
                  padding: "4px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: "var(--ttd-text-compact)",
                }}
              >
                <span style={iconSocketStyle(22)}>
                  <img src={resolveTieIcon(tie.relation)} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                </div>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{humanizeSlug(tie.relation)}</span>
                <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                  {formatNum(tie.score, 0)}
                </span>
              </div>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
