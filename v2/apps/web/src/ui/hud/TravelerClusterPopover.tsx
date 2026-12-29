/**
 * Anchored scrollable multi-traveler cluster picker popover (`map_view.gd:9042-9106`).
 *
 * Opens when clicking a map traveler cluster with `count > 1`, listing every cultivator
 * at that location with Inspect (`character`) and Follow actions.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, MapTravelerCluster } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { formatRealm, uiText, type UiLang } from "../components/panel_styles.js";
import { fetchWindowView } from "../components/window_runtime.js";
import {
  isCoveredByHigherSurface, isImeComposingEvent, isTextInputActive, isTopHudPopoverEsc, registerHudPopoverEsc,
} from "../input/input_guards.js";
import { hasOpenModalEscLayer } from "../overlays/modal_focus.js";

const ESC_ID = "traveler-cluster";

export interface TravelerClusterMember {
  readonly personId: string;
  readonly name: string;
  readonly subtitle: string;
}

export type MapTravelerClusterWithMembers = MapTravelerCluster & {
  readonly member_ids?: readonly string[];
};

export interface TravelerClusterPopoverProps {
  readonly cluster: MapTravelerClusterWithMembers | null;
  readonly anchorX: number;
  readonly anchorY: number;
  readonly observerMode?: boolean;
  readonly locale: string;
  readonly onInspect: (personId: string) => void;
  readonly onFollow: (personId: string, tile: readonly [number, number]) => void;
  readonly onClose: () => void;
}

const CARD_STYLE: CSSProperties = {
  position: "fixed",
  width: 288,
  maxHeight: 300,
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: 8,
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 10px 26px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  zIndex: "var(--ttd-z-map-context, 71)",
  pointerEvents: "auto",
};

const ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 6,
  padding: "5px 6px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-elevated)",
};

/** Builds fallback member list when live place/finder fetch has not populated all cluster entries. */
export function buildFallbackClusterMembers(
  cluster: MapTravelerCluster,
  lang: UiLang,
): readonly TravelerClusterMember[] {
  const out: TravelerClusterMember[] = [];
  if (cluster.sample_person_id !== null && cluster.sample_person_id.length > 0) {
    out.push({
      personId: cluster.sample_person_id,
      name: cluster.sample_name || cluster.sample_person_id,
      subtitle:
        cluster.lead_realm_tier != null
          ? formatRealm(cluster.lead_realm_tier, lang)
          : uiText(lang, "Lead Traveler", "Tu sĩ dẫn đầu", "领队修士"),
    });
  }
  return out;
}

/** Anchored scrollable popover listing cultivators inside a multi-traveler map cluster. */
export function TravelerClusterPopover({
  cluster,
  anchorX,
  anchorY,
  observerMode = false,
  locale,
  onInspect,
  onFollow,
  onClose,
}: TravelerClusterPopoverProps) {
  const lang: UiLang = locale === "vi" || locale === "zh_CN" ? locale : "en";
  const boxRef = useRef<HTMLDivElement | null>(null);
  const [members, setMembers] = useState<readonly TravelerClusterMember[]>([]);
  const [loading, setLoading] = useState(false);

  const memberIds = cluster?.member_ids;
  const hasExplicitMembers = Array.isArray(memberIds) && memberIds.length > 0;

  useEffect(() => {
    if (cluster === null) return undefined;
    const fallback = buildFallbackClusterMembers(cluster, lang);
    setMembers(fallback);
    if (!hasExplicitMembers || memberIds === undefined) {
      setLoading(false);
      return undefined;
    }
    let cancelled = false;
    setLoading(true);
    const loadMembers = async (): Promise<void> => {
      try {
        const results = await Promise.allSettled(
          memberIds.map((pid) =>
            fetchWindowView<CharacterView & { readonly kind: "character_detail" }>(
              { kind: "character_detail", person_id: pid },
              { autoImportWorld: false },
            ),
          ),
        );
        if (cancelled) return;
        const hydrated: TravelerClusterMember[] = [];
        for (let i = 0; i < memberIds.length; i += 1) {
          const pid = memberIds[i];
          if (pid === undefined || pid.length === 0) continue;
          const res = results[i];
          if (res?.status === "fulfilled") {
            const c = res.value;
            hydrated.push({
              personId: c.person_id,
              name: c.name || c.person_id,
              subtitle: `${formatRealm(c.realm_index, lang)}${c.sect_name ? ` · ${c.sect_name}` : ""}`,
            });
          } else {
            const sample = fallback.find((f) => f.personId === pid);
            hydrated.push(
              sample ?? {
                personId: pid,
                name: pid,
                subtitle: uiText(lang, "Traveler", "Hành khách", "行旅修士"),
              },
            );
          }
        }
        setMembers(hydrated.length > 0 ? hydrated : fallback);
      } catch {
        // Keep fallback sample member.
      } finally {
        if (!cancelled) setLoading(false);
      }
    };
    void loadMembers();
    return () => { cancelled = true; };
  }, [cluster, hasExplicitMembers, lang, memberIds]);

  useEffect(() => {
    if (cluster === null || typeof document === "undefined") return undefined;
    const unregisterEsc = registerHudPopoverEsc(ESC_ID, 71, onClose);
    const onPointerDown = (ev: PointerEvent): void => {
      if (ev.target instanceof Node && boxRef.current?.contains(ev.target)) return;
      onClose();
    };
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev)) return;
      // Anything opened over this popover owns Escape until it closes (`RC-067`).
      if (isCoveredByHigherSurface() || hasOpenModalEscLayer() || !isTopHudPopoverEsc(ESC_ID)) return;
      ev.preventDefault();
      ev.stopPropagation();
      onClose();
    };
    document.addEventListener("pointerdown", onPointerDown, true);
    window.addEventListener("keydown", onKeyDown, true);
    return () => {
      unregisterEsc();
      document.removeEventListener("pointerdown", onPointerDown, true);
      window.removeEventListener("keydown", onKeyDown, true);
    };
  }, [cluster, onClose]);

  if (cluster === null) return null;

  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const left = Math.max(12, Math.min(vw - 300, anchorX + 12));
  const top = Math.max(76, Math.min(vh - 316, anchorY + 8));

  return (
    <div
      ref={boxRef}
      style={{ ...CARD_STYLE, left, top }}
      role="dialog"
      aria-modal="false"
      aria-label={uiText(lang, "Travelers here", "Tu sĩ tại đây", "此处行旅修士")}
      data-testid="traveler-cluster-popover"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)" }}>
          {uiText(lang, `Travelers (${cluster.count})`, `Hành Khách (${cluster.count})`, `行旅修士 (${cluster.count})`)}
        </strong>
        <button
          type="button"
          className="ttd-chrome-btn"
          aria-label={uiText(lang, "Close", "Đóng", "关闭")}
          data-testid="btn-close-traveler-cluster"
          onClick={onClose}
        >
          ×
        </button>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 4, overflowY: "auto", maxHeight: 240 }}>
        {members.map((m) => (
          <div key={m.personId} style={ROW_STYLE} data-testid={`cluster-member-${m.personId}`}>
            <img src="/assets/icons/ui/win_character.png" alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {m.name}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {m.subtitle}
              </div>
            </div>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid={`btn-cluster-inspect-${m.personId}`}
              onClick={() => { playUiCue("button_click"); onInspect(m.personId); onClose(); }}
            >
              {uiText(lang, "Inspect", "Xem", "查看")}
            </button>
            {observerMode && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid={`btn-cluster-follow-${m.personId}`}
                onClick={() => { playUiCue("button_click"); onFollow(m.personId, cluster.tile); onClose(); }}
              >
                {uiText(lang, "Follow", "Theo", "跟随")}
              </button>
            )}
          </div>
        ))}
        {!loading && !hasExplicitMembers && cluster.count > members.length && (
          <div
            data-testid="cluster-unlisted-count"
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", padding: "2px 4px", fontStyle: "italic" }}
          >
            {uiText(
              lang,
              `+${cluster.count - members.length} other traveler(s) here (roster not provided).`,
              `+${cluster.count - members.length} hành khách khác tại đây (chưa có danh sách đầy đủ).`,
              `此处另有 ${cluster.count - members.length} 名行旅修士（当前快照未附名录）。`,
            )}
          </div>
        )}
        {loading && members.length < cluster.count && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", padding: "2px 4px" }}>
            {uiText(lang, "Loading travelers...", "Đang tải hành khách...", "正在载入行旅修士...")}
          </div>
        )}
      </div>
    </div>
  );
}
