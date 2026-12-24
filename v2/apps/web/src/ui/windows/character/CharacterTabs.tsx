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
import {
  LineageTreeCanvas,
  type LineageEdge,
  type LineageGeneration,
  type LineageNode,
} from "../../widgets/LineageTreeCanvas.js";
import {
  EntityLink,
  formatLt,
  formatNum,
  formatRealm,
  getWindowL10n,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  tLabel,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import {
  formatStatLabel,
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "./portrait_resolver.js";
import {
  PARCHMENT_SUBHEAD_STYLE,
  iconSocketStyle,
  realmIconUrl,
  resolveCongPhapIconUrl,
  resolveGearIconUrl,
  resolveTieIconUrl,
} from "./character_helpers.js";

export function CharacterBiographyTab({ data, lang }: { readonly data: CharacterView; readonly lang: UiLang }) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-biography-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} />
            {uiText(lang, "IDENTITY & RECORD", "THÂN THẾ & HỒ SƠ")}
          </span>
          <span style={{ fontSize: 10, fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>{data.person_id}</span>
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontSize: 12 }}>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Name", "Đạo hiệu")}
            </span>
            <strong>{data.name}{data.nickname !== null ? ` “${data.nickname}”` : ""}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Status", "Trạng thái")}
            </span>
            <strong style={{ color: data.alive ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>
              {data.alive ? uiText(lang, "Living", "Còn sống") : uiText(lang, "Deceased", "Đã mất")}
              {data.is_player ? ` · ${uiText(lang, "Player", "Đạo hữu")}` : ""}
            </strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Affiliation", "Môn phái")}
            </span>
            <span>
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <>
                  <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                  {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank)}` : ""}
                </>
              ) : (
                uiText(lang, "Loose Cultivator (tán tu)", "Tán tu")
              )}
            </span>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Location", "Chỗ ở hiện tại")}
            </span>
            <strong>{data.location_name ?? uiText(lang, "Wandering", "Du phương")}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Purse", "Linh thạch")}
            </span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(data.balance_lt)}</strong>
          </div>
          <div style={PANEL_KPI_STYLE}>
            <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>
              {uiText(lang, "Combat Rating", "Chiến lực T-1")}
            </span>
            <strong>{data.combat_rating !== null ? formatNum(data.combat_rating, 1) : uiText(lang, "Unrated", "Chưa xếp hạng")}</strong>
          </div>
        </div>
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span>{uiText(lang, "ACTIVE MANUALS (CÔNG PHÁP)", "CÔNG PHÁP ĐANG TU")}</span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.cong_phap.length}</span>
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
                fontSize: 12,
              }}
            >
              <span style={iconSocketStyle(28)}>
                <img src={resolveCongPhapIconUrl(slot.elements)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{slot.name}</div>
                <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                  {humanizeSlug(slot.slot)}
                  {slot.elements.length > 0 ? ` · ${slot.elements.join(", ")}` : ""}
                </div>
              </div>
              <span style={{ fontSize: 11, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>L{slot.layer}</span>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}

export function CharacterCombatTab({ data, lang }: { readonly data: CharacterView; readonly lang: UiLang }) {
  const [expandedStat, setExpandedStat] = useState<string | null>(
    data.stats.length > 0 ? (data.stats[0]?.key ?? null) : null,
  );

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-combat-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(34)}>
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div>
              <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
                {uiText(lang, "Combat Rating (T-1)", "Chiến lực (T-1)")}
              </div>
              <div style={{ fontSize: 18, fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                {data.combat_rating !== null ? formatNum(data.combat_rating, 1) : uiText(lang, "Unrated", "Chưa xếp hạng")}
              </div>
            </div>
          </div>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            data-testid="btn-character-formation"
            onClick={() => navigateToWindow("fight", data.person_id, "formation")}
          >
            {uiText(lang, "Formation Board", "Trận Đồ")} ({data.formation.slotted_arts})
          </button>
        </div>
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span>{tLabel("ui.character.stats", "8-Phase Stat Sheet", "Bảng Chỉ Số 8 Pha")}</span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.stats.length}</span>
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
                    fontSize: 12,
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

export function CharacterEquipmentTab({ data, lang }: { readonly data: CharacterView; readonly lang: UiLang }) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="character-equipment-tab">
      <section style={PANEL_CARD_STYLE}>
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_inventory.png" alt="" width={14} height={14} />
            {uiText(lang, "EQUIPPED GEAR", "PHÁP BẢO ĐANG DÙNG")}
          </span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.gear.length}</span>
        </div>
        {data.gear.length === 0 ? (
          <div style={{ fontSize: 12, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No equipped artifacts.", "Chưa trang bị pháp bảo.")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {data.gear.map((g) => (
              <div
                key={g.slot}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 7,
                  padding: "5px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-recess)",
                  fontSize: 11.5,
                }}
              >
                <span style={iconSocketStyle(28)}>
                  <img src={resolveGearIconUrl(g.slot, g.item_name)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {g.item_name ?? uiText(lang, "Empty", "Trống")}
                  </div>
                  <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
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
          <span>{uiText(lang, "CÔNG PHÁP SLOTS", "CÔNG PHÁP")}</span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.cong_phap.length}</span>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          {data.cong_phap.map((slot) => (
            <div
              key={slot.slot}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 7,
                padding: "4px 6px",
                borderRadius: 3,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: 12,
              }}
            >
              <span style={iconSocketStyle(26)}>
                <img src={resolveCongPhapIconUrl(slot.elements)} alt="" width={22} height={22} style={{ objectFit: "contain" }} />
              </span>
              <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", minWidth: 52 }}>{humanizeSlug(slot.slot)}</span>
              <span style={{ flex: 1, color: "var(--ttd-ink-dark)" }}>{slot.name}</span>
              <span style={{ fontSize: 10.5, fontWeight: 700, color: "var(--ttd-ink-muted)" }}>L{slot.layer}</span>
            </div>
          ))}
        </div>
      </section>

      <section style={PANEL_CARD_STYLE}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <span style={iconSocketStyle(32)}>
              <img src="/assets/icons/items/diagram_manual.png" alt="" width={26} height={26} style={{ objectFit: "contain" }} />
            </span>
            <div>
              <div style={{ fontSize: 11, fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                {uiText(lang, "Active Formation", "Trận Đồ Hiện Tại")}: {data.formation.diagram_name}
              </div>
              <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>
                {data.formation.slotted_arts} {uiText(lang, "slotted arts", "pháp thuật đã khảm")}
              </div>
            </div>
          </div>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            onClick={() => navigateToWindow("fight", data.person_id, "formation")}
          >
            {uiText(lang, "Edit", "Mở")}
          </button>
        </div>
      </section>
    </div>
  );
}

function buildLineageGraph(
  data: CharacterView,
  lang: UiLang,
  manifest: PortraitManifest | null,
): { readonly nodes: LineageNode[]; readonly edges: LineageEdge[] } {
  const nodes: LineageNode[] = [
    {
      id: data.person_id,
      name: data.name,
      roleLabel: uiText(lang, "Self", "Bản thân"),
      realmIndex: data.realm_index,
      realmLabel: data.realm_name,
      alive: data.alive,
      branch: "subject",
      generation: "self",
      portraitUrl: resolvePortraitUrl(data, manifest),
      isSubject: true,
    },
  ];
  const edges: LineageEdge[] = [];
  const seen = new Set<string>([data.person_id]);

  for (const tie of data.ties) {
    if (seen.has(tie.target_id)) continue;
    const rel = tie.relation.toLowerCase();
    let branch: "blood" | "su_mon" | null = null;
    let generation: LineageGeneration = "self";
    let parentToChild = false;

    if (rel.includes("grandmaster") || rel.includes("ancestor")) {
      branch = rel.includes("ancestor") ? "blood" : "su_mon";
      generation = "grand";
      parentToChild = true;
    } else if (rel.includes("master") || rel.includes("mentor") || rel.includes("teacher")) {
      branch = "su_mon";
      generation = "parent";
      parentToChild = true;
    } else if (rel.includes("disciple") || rel.includes("student")) {
      branch = "su_mon";
      generation = "child";
    } else if (rel.includes("parent") || rel.includes("father") || rel.includes("mother")) {
      branch = "blood";
      generation = "parent";
      parentToChild = true;
    } else if (rel.includes("child") || rel.includes("son") || rel.includes("daughter")) {
      branch = "blood";
      generation = "child";
    } else if (rel.includes("spouse") || rel.includes("dao_lu") || rel.includes("partner") || rel.includes("kin") || rel.includes("sibling") || rel.includes("family") || rel.includes("ket_nghia") || rel.includes("sworn")) {
      branch = "blood";
      generation = "self";
    }
    if (branch === null) continue;
    seen.add(tie.target_id);
    nodes.push({
      id: tie.target_id,
      name: tie.target_name,
      roleLabel: humanizeSlug(tie.relation),
      realmIndex: Math.max(0, data.realm_index),
      alive: true,
      branch,
      generation,
      portraitUrl: resolvePortraitUrl(
        {
          person_id: tie.target_id,
          name: tie.target_name,
          age: 40,
          realm_index: data.realm_index,
          sect_id: data.sect_id,
          sect_name: data.sect_name,
        },
        manifest,
      ),
    });
    edges.push(
      parentToChild
        ? { fromId: tie.target_id, toId: data.person_id, branch }
        : { fromId: data.person_id, toId: tie.target_id, branch },
    );
  }
  return { nodes, edges };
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
            {uiText(lang, "LIFESPAN & REALM PATH", "THỌ NGUYÊN & CẢNH GIỚI")}
          </span>
        </div>
        <div style={{ fontSize: 12, fontWeight: 600, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
          {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)} {uiText(lang, "years", "năm")} ({Math.max(0, Math.round(data.lifespan_max - data.age))}y {uiText(lang, "left", "còn lại")})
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
                  fontSize: 10,
                  textAlign: "center",
                }}
              >
                <img src={realmIconUrl(idx)} alt="" width={20} height={20} style={{ objectFit: "contain", opacity: passed || current ? 1 : 0.45 }} />
                <span style={{ fontWeight: current ? 700 : 500, lineHeight: 1.1 }}>{formatRealm(idx, lang)}</span>
              </div>
            );
          })}
        </div>
      </section>

      <section style={PANEL_SECTION_STYLE} data-testid="character-lineage-section">
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ties/kin.png" alt="" width={14} height={14} />
            {uiText(lang, "FAMILY & SƯ MÔN LINEAGE", "GIA PHẢ & SƯ MÔN")}
          </span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{lineage.nodes.length}</span>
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
            {uiText(lang, "RELATIONSHIP TIES", "NHÂN DUYÊN")}
          </span>
          <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{data.ties.length}</span>
        </div>
        {data.ties.length === 0 ? (
          <div style={{ fontSize: 12, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {data.ties.map((tie) => (
              <div
                key={`${tie.target_id}-${tie.relation}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 7,
                  padding: "4px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-light)",
                  fontSize: 12,
                }}
              >
                <span style={iconSocketStyle(22)}>
                  <img src={resolveTieIconUrl(tie.relation)} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                </div>
                <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>{humanizeSlug(tie.relation)}</span>
                <span style={{ fontSize: 11, fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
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
