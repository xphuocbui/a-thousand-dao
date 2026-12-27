/**
 * Searchable, sortable virtualized Sect Member Roster with column headers, zebra hover
 * tint, and rich Rosewood hover tooltips (`W21-10-03`, `W21-10-12`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { SectMemberRowDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  EntityLink,
  VirtualList,
  formatNum,
  formatRealm,
  type UiLang,
} from "../../components/index.js";
import {
  buildInlineTooltip,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import {
  formatSectRank,
  normalizeSectRankId,
  trSect,
} from "./sect_helpers.js";

export type SectRosterSortMode = "realm" | "contribution" | "name";

const ROSTER_RANK_WEIGHT: Readonly<Record<string, number>> = {
  tong_chu: 800,
  thai_thuong: 700,
  retired_head: 680,
  pho_tong_chu: 640,
  dai_truong_lao: 600,
  truong_lao: 500,
  khach_khanh: 480,
  ho_phap: 420,
  phong_chu: 400,
  chan_truyen: 320,
  chap_su: 260,
  noi_mon: 200,
  ngoai_mon: 120,
  de_tu: 100,
  tap_dich: 50,
  tan_tu: 0,
};

type ExtendedMemberRow = SectMemberRowDto & { readonly contribution?: number | null };

export interface SectRosterSectionProps {
  readonly members: readonly SectMemberRowDto[];
  readonly isSectHead: boolean;
  readonly playerIsMember: boolean;
  readonly playerPersonId: string | null;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onPromoteMember: (personId: string) => void;
}

/** Searchable, sortable virtualized member roster preserving `sect-roster-virtual`. */
export function SectRosterSection({
  members,
  isSectHead,
  playerIsMember,
  playerPersonId,
  disabledAll,
  lang,
  onPromoteMember,
}: SectRosterSectionProps) {
  const [searchText, setSearchText] = useState("");
  const [sortMode, setSortMode] = useState<SectRosterSortMode>("realm");
  const [hoveredId, setHoveredId] = useState<string | null>(null);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("sect-roster-search");
        if (el instanceof HTMLInputElement) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const visibleMembers = useMemo(() => {
    const q = fold(searchText.trim());
    const filtered = q.length === 0
      ? [...members]
      : members.filter((m) => {
          const hay = fold(`${m.name} ${formatSectRank(m.rank, lang)} ${formatRealm(m.realm_index, lang)}`);
          return hay.includes(q);
        });
    if (sortMode === "name") {
      filtered.sort((a, b) => a.name.localeCompare(b.name, lang === "vi" ? "vi" : "en"));
    } else if (sortMode === "contribution") {
      filtered.sort((a, b) => {
        const ca = (a as ExtendedMemberRow).contribution;
        const cb = (b as ExtendedMemberRow).contribution;
        if (typeof ca === "number" && typeof cb === "number" && ca !== cb) return cb - ca;
        const ra = ROSTER_RANK_WEIGHT[normalizeSectRankId(a.rank)] ?? 0;
        const rb = ROSTER_RANK_WEIGHT[normalizeSectRankId(b.rank)] ?? 0;
        return rb - ra || b.realm_index - a.realm_index || b.level - a.level;
      });
    } else {
      filtered.sort((a, b) => b.realm_index - a.realm_index || b.level - a.level || a.name.localeCompare(b.name));
    }
    return filtered;
  }, [lang, members, searchText, sortMode]);

  const showPromoteCol = isSectHead && playerIsMember;

  const renderMember = (m: SectMemberRowDto, idx: number) => {
    const rankSlug = normalizeSectRankId(m.rank);
    const rankLabel = formatSectRank(m.rank, lang);
    const realmText = formatRealm(m.realm_index, lang);
    const isLeader = rankSlug === "tong_chu";
    const isSenior =
      isLeader ||
      rankSlug === "pho_tong_chu" ||
      rankSlug === "dai_truong_lao" ||
      rankSlug === "truong_lao" ||
      rankSlug === "thai_thuong";
    const isHovered = hoveredId === m.person_id;
    const zebraBg = isLeader
      ? "var(--ttd-parchment-card)"
      : idx % 2 === 1
        ? "var(--ttd-parchment-base)"
        : "var(--ttd-row-paper)";
    const rowTip = createTooltipTriggerProps<HTMLDivElement>({
      entityKey: m.person_id,
      placement: "top-left",
      inlineFallback: buildInlineTooltip(
        m.person_id,
        m.name,
        `${rankLabel} · ${realmText} · ${formatNum(m.age, 0)}y`,
        trSect(lang, "Sect Member", "Đệ tử bản tông", "本宗弟子"),
      ),
    });

    return (
      <div
        {...rowTip}
        onMouseEnter={(ev) => {
          setHoveredId(m.person_id);
          rowTip.onMouseEnter(ev);
        }}
        onMouseLeave={(ev) => {
          setHoveredId((prev) => (prev === m.person_id ? null : prev));
          rowTip.onMouseLeave(ev);
        }}
        style={{
          display: "grid",
          gridTemplateColumns: showPromoteCol
            ? "minmax(0, 1.35fr) minmax(88px, 0.9fr) minmax(90px, 0.85fr) 44px 72px"
            : "minmax(0, 1.45fr) minmax(92px, 0.95fr) minmax(96px, 0.9fr) 46px",
          alignItems: "center",
          gap: 6,
          padding: "4px 8px",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          backgroundColor: isHovered ? "var(--ttd-row-paper-sel)" : zebraBg,
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
          color: "var(--ttd-ink-dark)",
          transition: "background-color 110ms ease",
        }}
      >
        <div style={{ minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          <EntityLink entityKey={m.person_id} label={m.name} targetKind="character" />
        </div>
        <span
          style={{
            justifySelf: "start",
            padding: "0 5px",
            borderRadius: 2,
            border: `1px solid ${isSenior ? "var(--ttd-sepia-line)" : "var(--ttd-parchment-border)"}`,
            backgroundColor: isLeader ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
            color: isLeader ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
            maxWidth: "100%",
          }}
        >
          {rankLabel}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
          {realmText}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textAlign: "right" }}>
          {formatNum(m.age, 0)}y
        </span>
        {showPromoteCol && (
          <div style={{ justifySelf: "end" }}>
            {m.person_id !== playerPersonId && !isLeader && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={disabledAll}
                data-testid={`btn-sect-promote-${m.person_id}`}
                onClick={() => onPromoteMember(m.person_id)}
              >
                {trSect(lang, "Promote", "Thăng cấp", "晋升")}
              </button>
            )}
          </div>
        )}
      </div>
    );
  };

  return (
    <section style={{ ...PANEL_CARD_STYLE, padding: "7px 8px", gap: 6, minHeight: 330 }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 700,
            color: "var(--ttd-ink-dark)",
          }}
        >
          <img src="/assets/icons/ui/sect_members.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
          {trSect(lang, "MEMBER ROSTER", "DANH SÁCH ĐỆ TỬ", "门人名册")}
          <span style={{ fontSize: "var(--ttd-text-xs)", fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
            ({visibleMembers.length}{visibleMembers.length !== members.length ? ` / ${members.length}` : ""})
          </span>
        </span>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <input
            id="sect-roster-search"
            type="search"
            className="ttd-input"
            value={searchText}
            onChange={(ev) => setSearchText(ev.currentTarget.value)}
            aria-label={trSect(lang, "Search roster", "Tìm đệ tử", "搜索名册")}
            placeholder={trSect(lang, "Search... (Ctrl+F)", "Tìm... (Ctrl+F)", "搜索... (Ctrl+F)")}
            data-testid="sect-roster-search"
            style={{ width: 170, height: 28, fontSize: "var(--ttd-text-xs)", padding: "2px 7px" }}
          />
          <select
            className="ttd-input"
            value={sortMode}
            onChange={(ev) => setSortMode(ev.currentTarget.value as SectRosterSortMode)}
            aria-label={trSect(lang, "Sort roster", "Sắp xếp danh sách", "名册排序")}
            data-testid="sect-roster-sort"
            style={{ width: 130, height: 28, fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
          >
            <option value="realm">{trSect(lang, "Sort: Realm", "Xếp: Cảnh giới", "排序：境界")}</option>
            <option value="contribution">{trSect(lang, "Sort: Contribution", "Xếp: Cống hiến", "排序：贡献")}</option>
            <option value="name">{trSect(lang, "Sort: Name", "Xếp: Tên", "排序：姓名")}</option>
          </select>
        </div>
      </div>

      {/* Column headers */}
      <div
        role="row"
        data-testid="sect-roster-headers"
        style={{
          display: "grid",
          gridTemplateColumns: showPromoteCol
            ? "minmax(0, 1.35fr) minmax(88px, 0.9fr) minmax(90px, 0.85fr) 44px 72px"
            : "minmax(0, 1.45fr) minmax(92px, 0.95fr) minmax(96px, 0.9fr) 46px",
          gap: 6,
          padding: "3px 8px",
          borderBottom: "1px solid var(--ttd-sepia-line)",
          backgroundColor: "var(--ttd-parchment-well)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          textTransform: "uppercase",
          letterSpacing: "0.04em",
          color: "var(--ttd-ink-gilt)",
        }}
      >
        <span>{trSect(lang, "Name", "Tên", "姓名")}</span>
        <span>{trSect(lang, "Rank", "Chức vị", "职阶")}</span>
        <span>{trSect(lang, "Realm", "Cảnh giới", "境界")}</span>
        <span style={{ textAlign: "right" }}>{trSect(lang, "Age", "Tuổi", "年龄")}</span>
        {showPromoteCol && <span style={{ textAlign: "right" }}>{trSect(lang, "Action", "Lệnh", "操作")}</span>}
      </div>

      <VirtualList
        items={visibleMembers}
        estimateSize={30}
        height={280}
        getItemKey={(m) => m.person_id}
        renderItem={(m, idx) => renderMember(m, idx)}
        testId="sect-roster-virtual"
        ariaLabel={trSect(lang, "Sect member roster", "Danh sách đệ tử", "门人名册")}
        emptyState={
          searchText.trim().length > 0
            ? trSect(lang, "No members match your search.", "Không tìm thấy đệ tử phù hợp.", "无符合搜索条件的弟子。")
            : trSect(lang, "No living members.", "Không có đệ tử còn sống.", "暂无在世弟子。")
        }
      />
    </section>
  );
}
