/**
 * Auto-registered `relationships` panel backed by live `ViewReq::Relationships` (`V17`).
 *
 * Un-hardcodes `met` via `data.met` / `character_finder` cross-reference, renders
 * `AdoptableCandidatesStrip`, Outliner `Pin` & `Visit` (staged in Season Focus), exact `outside_cap` / `next_evict`,
 * Giang Hồ status badges, and in-place search dimming (`0.45` opacity).
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type {
  CharacterFinderView, CharacterView, Command, FrontendBlock, RelationshipsView, WorldLegendsView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { toggleFrontendPin } from "../../shell/app_shell_helpers.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { usePortraitManifest } from "../character/use_portrait_manifest.js";
import {
  ERROR_NOTICE_STYLE, LIST_STACK_STYLE, NOTICE_STYLE, dispatchWindowCommand,
  formatUserCommandError, navigateToWindow, uiText, useResolvedSubject,
  useWindowLocale, useWindowQuery, warmImageUrls, type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { AdoptableCandidatesStrip } from "./AdoptableCandidatesStrip.js";
import { MetCard } from "./MetCard.js";
import { RelationshipsHeader } from "./RelationshipsHeader.js";
import { TieCard, playTieCommandSuccessSfx, type ExtendedTieRowDto } from "./TieCard.js";
import {
  classifyTieGroup, deriveAdoptableCandidates, deriveMetAcquaintances,
  matchesMetSearch, matchesTieSearch, resolveNextEvict, sortTieRows,
  type RelationshipsViewExtras, type TieFilterTabId, type TieSortKey,
} from "./tie_logic.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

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
  const { openOverlay } = useSimSession();
  const resolvedPersonId = useResolvedSubject("relationships", subject);
  const [filter, setFilter] = useState<TieFilterTabId>("all");
  const [searchText, setSearchText] = useState("");
  const [dimNonMatches, setDimNonMatches] = useState(true);
  const [sortKey, setSortKey] = useState<TieSortKey>("kind");
  const [compact, setCompact] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyTieId, setBusyTieId] = useState<string | null>(null);
  const [sectionOpenOverrides, setSectionOpenOverrides] = useState<Readonly<Record<string, boolean>>>({});
  usePortraitManifest(); // re-renders once portraits can be resolved
  const rootRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/badge_cat_duel.png", "/assets/icons/ui/bubble_people.png",
      "/assets/icons/ui/tie_debt.png", "/assets/icons/ui/tie_feud.png",
      "/assets/icons/ui/status_star.png", "/assets/icons/ui/win_sect.png",
      "/assets/icons/ui/win_places.png", "/assets/icons/ui/win_character.png",
      "/assets/ui/ornaments/seal_jade.png", "/assets/ui/ornaments/seal_vermilion.png",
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
  const metFinderQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    "relationships_met_finder",
    { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 40 },
  );
  const frontendQuery = useWindowQuery<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>(
    "relationships_frontend_pins",
    { kind: "frontend_state" },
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

  const pinnedSet = useMemo(() => new Set(frontendQuery.data?.frontend.outliner_pins ?? []), [frontendQuery.data?.frontend.outliner_pins]);

  const runAction = async (busyId: string, fn: () => Promise<WindowCommandResult>, cmd?: Command): Promise<void> => {
    setBusyTieId(busyId);
    setCmdStatus(null);
    const res = await fn();
    setBusyTieId(null);
    setCmdStatus(res);
    if (res.ok) {
      if (cmd === undefined || !playTieCommandSuccessSfx(cmd)) playUiCue("button_click");
    } else {
      playUiCue("refusal");
    }
  };

  const handleTogglePin = (personId: string): void => {
    const current = frontendQuery.data?.frontend ?? null;
    if (current === null) return;
    const toggled = toggleFrontendPin(current, personId);
    if (toggled.capped) {
      setCmdStatus({ ok: false, message: uiText(lang, "Outliner pin limit reached (12 max).", "Đã đạt giới hạn ghim (tối đa 12).", "关注栏已达上限（最多 12 个）。"), errorCode: "pin_cap" });
      playUiCue("refusal");
      return;
    }
    void runAction(`pin:${personId}`, () => dispatchWindowCommand({ kind: "update_frontend", frontend: toggled.next }));
  };

  const playerLocationId = playerCharQuery.data?.location_id ?? null;
  const handleVisit = (placeId: string, placeName: string | null): void => {
    if (playerLocationId !== null && placeId === playerLocationId) return;
    playUiCue("button_click");
    openOverlay("focus_comparison", placeId, { preselectId: "travel", targetPlaceId: placeId, targetPlaceName: placeName });
  };

  const data = query.data;
  const extras = (data ?? {}) as RelationshipsViewExtras;
  const playerId = playerCharQuery.data?.person_id ?? null;
  // A finished command's message belongs to the person it was issued for.
  useEffect(() => setCmdStatus(null), [resolvedPersonId]);
  const isSelfSubject = playerId !== null && data !== null && data.person_id === playerId;
  const headerName = data?.person_name?.trim() || subjectCharQuery.data?.name?.trim() || data?.person_id || "";
  const foldedSearch = fold(searchText);
  const allTies = (data?.ties ?? []) as readonly ExtendedTieRowDto[];

  const allMet = useMemo(
    () => data === null ? [] : deriveMetAcquaintances(extras.met, metFinderQuery.data?.rows ?? [], data.person_id, playerId, allTies),
    [allTies, data, extras.met, metFinderQuery.data?.rows, playerId],
  );

  const adoptableCandidates = useMemo(
    () => deriveAdoptableCandidates(extras, allTies, isSelfSubject),
    [allTies, extras, isSelfSubject],
  );

  const nextEvict = useMemo(
    () => data === null ? null : resolveNextEvict(extras, allTies, data.soft_count, data.soft_cap),
    [allTies, data, extras],
  );

  const tieMatches = (t: ExtendedTieRowDto) => matchesTieSearch(t, foldedSearch, t.target_sect_id ? sectNameById.get(t.target_sect_id) ?? "" : "");
  const metMatches = (m: (typeof allMet)[number]) => matchesMetSearch(m, foldedSearch, m.sect_id ? sectNameById.get(m.sect_id) ?? "" : (m.sect_name ?? ""));

  const grouped = useMemo(() => {
    const pinned: ExtendedTieRowDto[] = [];
    const feud: ExtendedTieRowDto[] = [];
    const soft: ExtendedTieRowDto[] = [];
    for (const tie of allTies) {
      if (!dimNonMatches && !tieMatches(tie)) continue;
      const g = classifyTieGroup(tie);
      if (g === "pinned") pinned.push(tie);
      else if (g === "feud") feud.push(tie);
      else soft.push(tie);
    }
    const metFiltered = dimNonMatches ? allMet : allMet.filter(metMatches);
    return {
      pinned: sortTieRows(pinned, sortKey),
      feud: sortTieRows(feud, sortKey),
      soft: sortTieRows(soft, sortKey),
      met: metFiltered,
    };
  }, [allMet, allTies, dimNonMatches, foldedSearch, sectNameById, sortKey]);

  const matchedCounts = useMemo(() => {
    const p = allTies.filter((t) => classifyTieGroup(t) === "pinned" && tieMatches(t)).length;
    const f = allTies.filter((t) => classifyTieGroup(t) === "feud" && tieMatches(t)).length;
    const s = allTies.filter((t) => classifyTieGroup(t) === "soft" && tieMatches(t)).length;
    const m = allMet.filter(metMatches).length;
    return { all: p + f + s + m, pinned: p, feud: f, soft: s, met: m };
  }, [allMet, allTies, foldedSearch, sectNameById]);

  const visibleSections = filter === "all" ? LEDGER_SECTIONS : LEDGER_SECTIONS.filter((sec) => sec.id === filter);
  const softRoom = data !== null ? Math.max(0, data.soft_cap - data.soft_count) : 0;
  const totalCount = allTies.length + allMet.length;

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
        softRoom={softRoom} outsideCap={extras.outside_cap ?? 0} nextEvict={nextEvict}
        searchText={searchText} onSearchChange={setSearchText}
        dimNonMatches={dimNonMatches} onToggleDimNonMatches={() => setDimNonMatches((prev) => !prev)}
        matchedCount={filter === "all" ? matchedCounts.all : matchedCounts[filter]} totalCount={totalCount}
        sortKey={sortKey} onSortChange={setSortKey} activeFilter={filter} onFilterChange={setFilter} counts={matchedCounts}
      />

      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="ties-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}
      {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading ties...", "Đang tải nhân duyên...", "正在载入羁绊...")}</div>}
      <QueryErrorNotice query={query} lang={lang} />
      {data !== null && allTies.length === 0 && (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "0 2px" }}>
          {uiText(lang, "You hold no ties yet.", "Bạn chưa có nhân duyên nào.", "你目前尚未结下任何羁绊。")}
        </div>
      )}

      {data !== null && (
        <AdoptableCandidatesStrip
          candidates={adoptableCandidates} compact={compact} lang={lang} busy={locked || busyTieId !== null}
          dimMode={dimNonMatches} isMatch={(name) => foldedSearch.length === 0 || fold(name).includes(foldedSearch)}
          onAdopt={(pid) => void runAction(`adopt:${pid}`, () => dispatchWindowCommand({ kind: "adopt_disciple_as_child", person_id: pid }))}
        />
      )}

      {data !== null && visibleSections.map((sec) => {
        const items = grouped[sec.id];
        const isEmpty = items.length === 0;
        const expanded = sectionOpenOverrides[sec.id] ?? !isEmpty;
        return (
          <section key={sec.id} className="ttd-v1-inset" style={{ padding: "4px 8px 6px", display: "flex", flexDirection: "column", gap: 6 }} data-testid={`ties-section-${sec.id}`}>
            <button
              type="button" aria-expanded={expanded}
              onClick={() => { setSectionOpenOverrides((prev) => ({ ...prev, [sec.id]: !expanded })); playUiCue("tab_switch"); }}
              style={{ height: 32, display: "flex", alignItems: "center", gap: 7, width: "100%", padding: 0, border: "none", background: "transparent", cursor: "pointer", textAlign: "left" }}
            >
              <img src={sec.iconUrl} alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
              <h3 style={SEC_TITLE_STYLE}>{uiText(lang, sec.en, sec.vi, sec.zh)}</h3>
              <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, minWidth: 24, width: "auto" }} />
              <span style={COUNT_PILL_STYLE}>
                <img src={sec.sealUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {matchedCounts[sec.id]}
              </span>
              <span aria-hidden="true" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", width: 12, textAlign: "center" }}>{expanded ? "▾" : "▸"}</span>
            </button>

            {expanded && (
              isEmpty ? (
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "2px 6px" }}>{uiText(lang, "none", "không có", "无")}</div>
              ) : (
                <div style={{ display: "grid", gridTemplateColumns: compact || items.length === 1 ? "1fr" : "repeat(2, minmax(0, 1fr))", gap: 6 }}>
                  {sec.id === "met"
                    ? grouped.met.map((met) => (
                        <MetCard
                          key={met.id} met={met} sectName={met.sect_id ? sectNameById.get(met.sect_id) ?? null : null}
                          pinned={pinnedSet.has(met.id)} dimmed={dimNonMatches && !metMatches(met)}
                          lang={lang} busy={locked || busyTieId !== null} playerLocationId={playerLocationId}
                          onPin={handleTogglePin} onVisit={handleVisit}
                        />
                      ))
                    : (items as readonly ExtendedTieRowDto[]).map((tie) => (
                        <TieCard
                          key={tie.tie_id} tie={tie} sectName={tie.target_sect_id ? sectNameById.get(tie.target_sect_id) ?? null : null}
                          playerId={playerId} playerLocationId={playerLocationId} isSelfSubject={isSelfSubject}
                          subjectRealmIndex={subjectCharQuery.data?.realm_index ?? null}
                          subjectAge={subjectCharQuery.data?.age ?? null}
                          subjectSectId={subjectCharQuery.data?.sect_id ?? null}
                          outlinerPinned={pinnedSet.has(tie.target_id)} dimmed={dimNonMatches && !tieMatches(tie)}
                          lang={lang} busy={locked || busyTieId !== null}
                          onVerb={(t, v) => void runAction(t.tie_id, () => dispatchWindowCommand({ kind: "interact_npc", target_id: t.target_id, verb: v, note: null }))}
                          onCommand={(t, cmd) => void runAction(t.tie_id, () => dispatchWindowCommand(cmd), cmd)}
                          onPin={handleTogglePin} onVisit={handleVisit}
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
