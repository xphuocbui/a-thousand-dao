/**
 * Auto-registered `relationships` panel backed by live `ViewReq::Relationships` (`V17`).
 *
 * Renders `RelationshipsHeader`, optional `"You hold no ties yet."`, 4 bordered `.ttd-v1-inset`
 * sections with 34px brass-filigree headers & 2-col card grid, plus `<WindowHostFooter>`.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, Command, RelationshipsView, WorldLegendsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE, LIST_STACK_STYLE, NOTICE_STYLE, dispatchWindowCommand,
  formatUserCommandError, navigateToWindow, uiText, useResolvedSubject,
  useWindowLocale, useWindowQuery, warmImageUrls, type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { RelationshipsHeader } from "./RelationshipsHeader.js";
import { TieCard, playTieCommandSuccessSfx, type ExtendedTieRowDto } from "./TieCard.js";
import { classifyTieGroup, sortTieRows, type TieFilterTabId, type TieSortKey } from "./tie_logic.js";

export const route: WindowRouteMeta = {
  kind: "relationships",
  surface: "panel",
  hotkey: "r",
  titleKey: "ui.relationships.title",
};

const LEDGER_SECTIONS: readonly {
  readonly id: "pinned" | "feud" | "soft" | "met";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
  readonly sealUrl: string;
}[] = [
  { id: "pinned", en: "PINNED", vi: "ĐÃ GHIM", zh: "命定羁绊", iconUrl: "/assets/icons/ui/status_star.png", sealUrl: "/assets/ui/ornaments/seal_jade.png" },
  { id: "feud", en: "FEUDS", vi: "THÙ OÁN", zh: "宿怨仇敌", iconUrl: "/assets/icons/ui/tie_feud.png", sealUrl: "/assets/ui/ornaments/seal_vermilion.png" },
  { id: "soft", en: "SOFT TIES AND DEBTS", vi: "GIAO TÌNH & ÂN NỢ", zh: "泛交与恩债", iconUrl: "/assets/icons/ui/tie_debt.png", sealUrl: "/assets/ui/ornaments/seal_jade.png" },
  { id: "met", en: "MET, NO TIE", vi: "TỪNG GẶP, CHƯA KẾT GIAO", zh: "一面之缘", iconUrl: "/assets/icons/ui/bubble_people.png", sealUrl: "/assets/ui/ornaments/seal_jade.png" },
];

const COUNT_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 7px", borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-bg)", border: "1px solid var(--ttd-brass-dim)",
  color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
  fontVariantNumeric: "tabular-nums",
};

const SEC_TITLE_STYLE: CSSProperties = {
  margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)",
  fontWeight: 700, color: "var(--ttd-ink-gilt)", letterSpacing: "0.04em", whiteSpace: "nowrap",
};

function RelationshipsPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedPersonId = useResolvedSubject("relationships", subject);
  const [filter, setFilter] = useState<TieFilterTabId>("all");
  const [searchText, setSearchText] = useState("");
  const [sortKey, setSortKey] = useState<TieSortKey>("kind");
  const [compact, setCompact] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyTieId, setBusyTieId] = useState<string | null>(null);
  const [sectionOpenOverrides, setSectionOpenOverrides] = useState<Readonly<Record<string, boolean>>>({});
  const [, setManifestReady] = useState(0);
  const rootRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
    void warmImageUrls([
      "/assets/icons/ui/badge_cat_duel.png",
      "/assets/icons/ui/bubble_people.png",
      "/assets/icons/ui/tie_debt.png",
      "/assets/icons/ui/tie_feud.png",
      "/assets/icons/ui/status_star.png",
      "/assets/icons/ui/win_sect.png",
      "/assets/icons/ui/win_places.png",
      "/assets/icons/ui/win_character.png",
      "/assets/ui/ornaments/seal_jade.png",
      "/assets/ui/ornaments/seal_vermilion.png",
    ]);
  }, []);

  useEffect(() => {
    const el = rootRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver((entries) => {
      const w = entries[0]?.contentRect.width ?? 0;
      if (w > 0) setCompact(w < 680);
    });
    obs.observe(el);
    return () => obs.disconnect();
  }, []);

  const query = useWindowQuery<RelationshipsView & { readonly kind: "relationships" }>(
    `relationships:${resolvedPersonId || "player"}`,
    { kind: "relationships", person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null },
  );
  const playerCharQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail:rel_player",
    { kind: "character_detail", person_id: null },
  );
  const subjectCharQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:rel_hdr:${resolvedPersonId || "player"}`,
    { kind: "character_detail", person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null },
  );
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "finder_sect_catalog",
    { kind: "world_legends" },
  );

  const sectNameById = useMemo(() => {
    const map = new Map<string, string>();
    for (const gp of legendsQuery.data?.great_powers ?? []) map.set(gp.sect_id, gp.name);
    return map;
  }, [legendsQuery.data?.great_powers]);

  const runTieAction = async (
    tie: ExtendedTieRowDto,
    fn: () => Promise<WindowCommandResult>,
    cmd?: Command,
  ): Promise<void> => {
    setBusyTieId(tie.tie_id);
    setCmdStatus(null);
    const res = await fn();
    setBusyTieId(null);
    setCmdStatus(res);
    if (res.ok) {
      if (cmd === undefined || !playTieCommandSuccessSfx(cmd)) playUiCue("button_click");
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const playerId = playerCharQuery.data?.person_id ?? null;
  const isSelfSubject = playerId !== null && data !== null && data.person_id === playerId;
  const headerName = data?.person_name?.trim() || subjectCharQuery.data?.name?.trim() || data?.person_id || "";
  const foldedSearch = fold(searchText);
  const allTies = data?.ties ?? [];
  const searchMatched = useMemo(() => {
    if (foldedSearch.length === 0) return allTies;
    return allTies.filter((t) => {
      const sect = t.target_sect_id ? sectNameById.get(t.target_sect_id) ?? "" : "";
      return fold(`${t.target_name} ${t.label} ${t.category} ${sect}`).includes(foldedSearch);
    });
  }, [allTies, foldedSearch, sectNameById]);

  const grouped = useMemo(() => {
    const pinned: ExtendedTieRowDto[] = [];
    const feud: ExtendedTieRowDto[] = [];
    const soft: ExtendedTieRowDto[] = [];
    for (const tie of searchMatched) {
      const g = classifyTieGroup(tie);
      if (g === "pinned") pinned.push(tie);
      else if (g === "feud") feud.push(tie);
      else soft.push(tie);
    }
    return {
      pinned: sortTieRows(pinned, sortKey),
      feud: sortTieRows(feud, sortKey),
      soft: sortTieRows(soft, sortKey),
      met: [] as ExtendedTieRowDto[],
    };
  }, [searchMatched, sortKey]);

  const counts = { all: searchMatched.length, pinned: grouped.pinned.length, feud: grouped.feud.length, soft: grouped.soft.length, met: 0 };
  const visibleSections = filter === "all" ? LEDGER_SECTIONS : LEDGER_SECTIONS.filter((sec) => sec.id === filter);
  const softRoom = data !== null ? Math.max(0, data.soft_cap - data.soft_count) : 0;

  const capsSlot = data !== null ? (
    <span>
      {uiText(lang, "Ties", "Định mệnh", "羁绊")}{" "}
      <strong style={{ color: "var(--ttd-ink-gilt)" }} data-testid="ties-pinned-cap">{data.pinned_count} / {data.pinned_cap}</strong>
      {" · "}
      {uiText(lang, "Soft slots", "Ô giao tình", "泛交栏")}{" "}
      <strong style={{ color: "var(--ttd-ink-gilt)" }} data-testid="ties-soft-cap">{data.soft_count} / {data.soft_cap}</strong>
    </span>
  ) : (
    <span>{uiText(lang, "Loading ties...", "Đang tải nhân duyên...", "正在载入羁绊...")}</span>
  );

  return (
    <div ref={rootRef} style={LIST_STACK_STYLE} data-testid="window-relationships">
      <RelationshipsHeader
        lang={lang} headerName={headerName} isSelfSubject={isSelfSubject} capsSlot={capsSlot}
        softRoom={softRoom} searchText={searchText} onSearchChange={setSearchText}
        matchedCount={filter === "all" ? counts.all : counts[filter]} totalCount={allTies.length}
        sortKey={sortKey} onSortChange={setSortKey} activeFilter={filter} onFilterChange={setFilter} counts={counts}
      />

      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="ties-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading ties...", "Đang tải nhân duyên...", "正在载入羁绊...")}</div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>
      )}
      {data !== null && allTies.length === 0 && (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "0 2px" }}>
          {uiText(lang, "You hold no ties yet.", "Bạn chưa có nhân duyên nào.", "你目前尚未结下任何羁绊。")}
        </div>
      )}

      {data !== null && visibleSections.map((sec) => {
        const items = grouped[sec.id];
        const isEmpty = items.length === 0;
        const expanded = sectionOpenOverrides[sec.id] ?? !isEmpty;
        return (
          <section key={sec.id} className="ttd-v1-inset" style={{ padding: "4px 8px 6px", display: "flex", flexDirection: "column", gap: 6 }} data-testid={`ties-section-${sec.id}`}>
            <button
              type="button"
              aria-expanded={expanded}
              onClick={() => {
                setSectionOpenOverrides((prev) => ({ ...prev, [sec.id]: !expanded }));
                playUiCue("tab_switch");
              }}
              style={{
                height: 32, display: "flex", alignItems: "center", gap: 7, width: "100%",
                padding: 0, border: "none", background: "transparent", cursor: "pointer", textAlign: "left",
              }}
            >
              <img src={sec.iconUrl} alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
              <h3 style={SEC_TITLE_STYLE}>{uiText(lang, sec.en, sec.vi, sec.zh)}</h3>
              <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, minWidth: 24, width: "auto" }} />
              <span style={COUNT_PILL_STYLE}>
                <img src={sec.sealUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {items.length}
              </span>
              <span aria-hidden="true" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", width: 12, textAlign: "center" }}>
                {expanded ? "▾" : "▸"}
              </span>
            </button>

            {expanded && (
              isEmpty ? (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "2px 6px" }}>
                  {uiText(lang, "none", "không có", "无")}
                </div>
              ) : (
                <div style={{ display: "grid", gridTemplateColumns: compact || items.length === 1 ? "1fr" : "repeat(2, minmax(0, 1fr))", gap: 6 }}>
                  {items.map((tie) => (
                    <TieCard
                      key={tie.tie_id} tie={tie}
                      sectName={tie.target_sect_id ? sectNameById.get(tie.target_sect_id) ?? null : null}
                      playerId={playerId} isSelfSubject={isSelfSubject}
                      subjectRealmIndex={subjectCharQuery.data?.realm_index ?? null}
                      subjectAge={subjectCharQuery.data?.age ?? null}
                      subjectSectId={subjectCharQuery.data?.sect_id ?? null}
                      lang={lang} busy={locked || busyTieId !== null}
                      onVerb={(t, v) => void runTieAction(t, () => dispatchWindowCommand({ kind: "interact_npc", target_id: t.target_id, verb: v, note: null }))}
                      onCommand={(t, cmd) => void runTieAction(t, () => dispatchWindowCommand(cmd), cmd)}
                    />
                  ))}
                </div>
              )
            )}
          </section>
        );
      })}

      <WindowHostFooter>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "flex-end", width: "100%" }}>
          <button type="button" className="ttd-v1-footer-btn" data-testid="btn-relationships-open-character" onClick={() => navigateToWindow("character", resolvedPersonId)}>
            <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
            <span>{uiText(lang, "Character ›", "Nhân vật ›", "人物 ›")}</span>
          </button>
        </div>
      </WindowHostFooter>
    </div>
  );
}

export default RelationshipsPanel;
