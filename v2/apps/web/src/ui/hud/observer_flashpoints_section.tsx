/**
 * `Opening Flashpoints` (`T-078`): the 3-4 curated continental tensions of the world's first season, each with
 * `Jump` (camera), `Watch` (watchlist) and `Follow` (camera follow on the lead cultivator).
 */

import { useCallback, useState, type CSSProperties } from "react";
import type {
  CharacterView,
  ObserverDashboardView,
  OpeningFlashpointDto,
  PlaceDetailView,
} from "@ttd/bridge-types";
import { warnBackgroundFailure } from "../components/mutation_feedback.js";
import { uiText, type UiLang } from "../components/panel_styles.js";
import {
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  jumpToProvinceTile,
} from "../components/window_runtime.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { requestObserverFollow } from "./observer_dock_store.js";

const FLASHPOINT_ART: Readonly<Record<string, string>> = {
  border_dispute: "/assets/art/ui_banners/observer_war_header.png",
  prodigy_breakthrough: "/assets/art/ui_banners/arc_prodigy_rivalry.png",
  contested_relic: "/assets/art/ui_banners/arc_relic_scramble.png",
  brewing_schism: "/assets/art/ui_banners/arc_sect_schism.png",
};

export interface FlashpointWatchTarget {
  readonly watchKind: "person" | "sect" | "place";
  readonly targetId: string;
}

const WATCH_ID_RE: Readonly<Record<FlashpointWatchTarget["watchKind"], RegExp>> = {
  person: /^p\d+$/,
  sect: /^s\d+$/,
  place: /^l\d+$/,
};

/**
 * The primary entity plus the opposing one of the same kind, so a dispute is watched from both sides. A contested
 * relic's second id is the item, which cannot be watched.
 */
export function flashpointWatchTargets(fp: OpeningFlashpointDto): readonly FlashpointWatchTarget[] {
  const watchKind = fp.primary_kind === "sect" || fp.primary_kind === "place" ? fp.primary_kind : "person";
  const ids = [fp.primary_id];
  const second = fp.secondary_id?.trim() ?? "";
  if (fp.kind !== "contested_relic" && second !== fp.primary_id && WATCH_ID_RE[watchKind].test(second)) ids.push(second);
  return ids.map((targetId) => ({ watchKind, targetId }));
}

export function isFlashpointWatched(fp: OpeningFlashpointDto, watchedIds: ReadonlySet<string>): boolean {
  return flashpointWatchTargets(fp).every((t) => watchedIds.has(t.targetId));
}

/** Cultivator the camera follows: the primary person, else the first named participant. */
export function flashpointLeadPid(fp: OpeningFlashpointDto): string | null {
  return fp.primary_kind === "person" ? fp.primary_id : (fp.person_ids[0] ?? null);
}

function warnToast(title: string): void {
  window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title } }));
}

/** Live handlers behind the three buttons. */
export function useFlashpointActions(
  lang: UiLang,
  dashboard: ObserverDashboardView | null,
  onOpenPlace?: (placeId: string) => void,
): {
  readonly busyId: string | null;
  readonly onJump: (fp: OpeningFlashpointDto) => void;
  readonly onWatch: (fp: OpeningFlashpointDto) => void;
  readonly onFollow: (fp: OpeningFlashpointDto) => void;
} {
  const [busyId, setBusyId] = useState<string | null>(null);

  const onJump = useCallback((fp: OpeningFlashpointDto): void => {
    void (async () => {
      let placeId = fp.place_id?.trim() ?? "";
      const lead = flashpointLeadPid(fp);
      if (placeId.length === 0 && lead !== null) {
        const ch = await fetchWindowView<CharacterView & { readonly kind: "character_detail" }>({ kind: "character_detail", person_id: lead });
        placeId = ch.location_id ?? "";
      }
      if (placeId.length > 0) {
        const place = await fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>({ kind: "place_detail", place_id: placeId });
        if (place.tile !== null && jumpToProvinceTile(place.tile, 8)) return;
        if (onOpenPlace !== undefined) { onOpenPlace(placeId); return; }
      }
      warnToast(uiText(lang, "This flashpoint has no known location.", "Điểm nóng này chưa rõ địa điểm.", "此风云之地位置不明。"));
    })().catch((err: unknown) => {
      warnBackgroundFailure("flashpoint_jump", err);
      warnToast(uiText(lang, "Could not locate this flashpoint.", "Không thể định vị điểm nóng này.", "无法定位此风云之地。"));
    });
  }, [lang, onOpenPlace]);

  const onWatch = useCallback((fp: OpeningFlashpointDto): void => {
    if (busyId !== null) return;
    const watchedIds = new Set((dashboard?.watched ?? []).map((w) => w.target_id));
    const watched = !isFlashpointWatched(fp, watchedIds);
    setBusyId(fp.id);
    void (async () => {
      for (const t of flashpointWatchTargets(fp)) {
        if (watchedIds.has(t.targetId) === watched) continue;
        const res = await dispatchWindowCommand({ kind: "observer_watch", watch_kind: t.watchKind, target_id: t.targetId, watched });
        if (!res.ok) { warnToast(formatUserCommandError(res, lang)); return; }
      }
    })().finally(() => setBusyId(null));
  }, [busyId, dashboard, lang]);

  const onFollow = useCallback((fp: OpeningFlashpointDto): void => {
    const lead = flashpointLeadPid(fp);
    if (lead !== null) requestObserverFollow(lead);
  }, []);

  return { busyId, onJump, onWatch, onFollow };
}

const BTN: CSSProperties = {
  flex: 1,
  height: 22,
  padding: "0 6px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};
const BTN_ON: CSSProperties = { ...BTN, backgroundColor: "var(--ttd-tab-active-bg)", border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)" };
const BTN_OFF: CSSProperties = { ...BTN, opacity: 0.5, cursor: "not-allowed" };
const CLAMP: CSSProperties = { display: "-webkit-box", WebkitLineClamp: 2, WebkitBoxOrient: "vertical", overflow: "hidden" };

export function OpeningFlashpointsSection({
  flashpoints,
  lang,
  watchedIds,
  followedPid,
  busyId,
  onJump,
  onWatch,
  onFollow,
  onDismiss,
}: {
  readonly flashpoints: readonly OpeningFlashpointDto[];
  readonly lang: UiLang;
  readonly watchedIds: ReadonlySet<string>;
  readonly followedPid: string;
  readonly busyId: string | null;
  readonly onJump: (fp: OpeningFlashpointDto) => void;
  readonly onWatch: (fp: OpeningFlashpointDto) => void;
  readonly onFollow: (fp: OpeningFlashpointDto) => void;
  readonly onDismiss: () => void;
}) {
  if (flashpoints.length === 0) return null;
  return (
    <section data-testid="observer-opening-flashpoints" style={{ display: "flex", flexDirection: "column", gap: 5, flexShrink: 0 }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", letterSpacing: "0.05em", textTransform: "uppercase" }}>
          {uiText(lang, `Opening Flashpoints (${flashpoints.length})`, `Điểm Nóng Khai Cuộc (${flashpoints.length})`, `开局风云 (${flashpoints.length})`)}
        </strong>
        <button type="button" style={{ ...BTN, flex: "0 0 auto" }} data-testid="btn-flashpoints-dismiss" onClick={onDismiss}>
          {uiText(lang, "Hide", "Ẩn", "隐藏")}
        </button>
      </div>
      {flashpoints.map((fp) => {
        const watched = isFlashpointWatched(fp, watchedIds);
        const lead = flashpointLeadPid(fp);
        const following = lead !== null && lead === followedPid;
        const busy = busyId === fp.id;
        return (
          <article
            key={fp.id}
            data-testid={`flashpoint-${fp.id}`}
            data-flashpoint-kind={fp.kind}
            style={{ display: "flex", flexDirection: "column", gap: 5, padding: "6px 7px", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", border: `1px solid ${watched || following ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`, fontSize: "var(--ttd-text-xs)" }}
          >
            <div
              style={{ display: "flex", gap: 7, alignItems: "flex-start" }}
              {...createTooltipTriggerProps<HTMLDivElement>({
                entityKey: `ui:pulse:flashpoint:${fp.id}`,
                inlineFallback: buildInlineTooltip(`ui:pulse:flashpoint:${fp.id}`, fp.title, fp.summary),
                placement: "bottom-left",
              })}
            >
              <img src={FLASHPOINT_ART[fp.kind] ?? "/assets/icons/ui/medallion_world_happenings.png"} alt="" width={42} height={42} style={{ width: 42, height: 42, flexShrink: 0, objectFit: "cover", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)" }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ ...CLAMP, fontWeight: 700, color: "var(--ttd-gold-tab)", lineHeight: 1.25 }}>{fp.title}</div>
                <div style={{ ...CLAMP, color: "var(--ttd-bone-muted)", lineHeight: 1.3 }}>{fp.summary}</div>
                {fp.place_name != null && fp.place_name.length > 0 && (
                  <div style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{fp.place_name}</div>
                )}
              </div>
            </div>
            <div style={{ display: "flex", gap: 4 }}>
              <button type="button" style={BTN} data-testid={`btn-flashpoint-jump-${fp.id}`} aria-label={uiText(lang, `Jump to ${fp.title}`, `Đến ${fp.title}`, `前往${fp.title}`)} onClick={() => onJump(fp)}>
                {uiText(lang, "Jump", "Đến", "前往")}
              </button>
              <button type="button" style={busyId !== null ? BTN_OFF : watched ? BTN_ON : BTN} disabled={busyId !== null} aria-busy={busy} aria-pressed={watched} data-testid={`btn-flashpoint-watch-${fp.id}`} aria-label={uiText(lang, `Watch ${fp.title}`, `Theo dõi ${fp.title}`, `关注${fp.title}`)} onClick={() => onWatch(fp)}>
                {watched ? uiText(lang, "Watching", "Đang theo dõi", "已关注") : uiText(lang, "Watch", "Theo dõi", "关注")}
              </button>
              <button type="button" style={lead === null ? BTN_OFF : following ? BTN_ON : BTN} disabled={lead === null} aria-pressed={following} data-testid={`btn-flashpoint-follow-${fp.id}`} aria-label={uiText(lang, `Follow the lead of ${fp.title}`, `Bám theo nhân vật chính của ${fp.title}`, `跟随${fp.title}的主角`)} onClick={() => onFollow(fp)}>
                {following ? uiText(lang, "Following", "Đang bám", "跟随中") : uiText(lang, "Follow", "Bám theo", "跟随")}
              </button>
            </div>
          </article>
        );
      })}
    </section>
  );
}
