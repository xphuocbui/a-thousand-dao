/**
 * Auto-registered `event_modal` Z7 overlay (`zLayer: "z7"`).
 *
 * Mirrors v1 `centre_window.gd` + `T-109` / `T-121`:
 * - Narrative events: speaker portrait medallion (`<PlaceholderArt>` on missing/failed portrait) +
 *   server `speaker_name`, chain badges, server-authoritative `EventTalismanAidBar` (`sym_talisman.png`),
 *   `EventPrepOverrideBar`, choice breakdown tooltips, Way medallions.
 * - Minimize / Peek Map toggle (`btn-event-minimize` -> pulsing `EventMinimizedPill`), preserving Esc stack.
 * - Inline Cancel-first confirmation on irreversible lethal event choices & Mercy `execute`
 *   (unwinding on `Escape` via `useModalEscLayer` before closing/minimizing).
 */

import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, Command, PendingModalPayload, PendingModalView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { normalizeCastPortraitUrl } from "../hud/hud_format.js";
import { useSimSession } from "../hud/use_world_session.js";
import { isCoveredByHigherSurface, isImeComposingEvent, isTextInputActive } from "../input/input_guards.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { hasOpenModalEscLayer, useModalEscLayer, useModalFocusTrap } from "./modal_focus.js";
import { setEventModalMinimized } from "./event_modal_minimize_store.js";
import { EventMercySection } from "./EventMercySection.js";
import { EventChoicesList, InlinePerkOffers } from "./EventModalSections.js";
import { EventMinimizedPill, EventTalismanAidBar } from "./event_talisman_bar.js";
import {
  EVENT_BODY_WELL_STYLE, EventAuxPayloadSection, EventPrepOverrideBar, SeasonSummarySection, resolveEventModalChrome,
} from "./event_modal_chrome.js";
import {
  formatCleanAckToast, inferEventBannerId, isLethalEventChoice, isLethalMercyAction, isPendingModalPayload,
  isSeasonSummaryPayload, mercyActionFallback, resolveEventSpeakerName, resolveEventTalismanAid,
  resolveMercyOptionForKey, resolveWireChoiceId,
} from "./event_modal_helpers.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, PlaceholderArt, RichMarkupText, WATERMARK_BAGUA_URL, closeAllWindowTooltips,
  dispatchWindowCommand, formatUserCommandError, isWindowTooltipOpen, resolveBannerArt, resolvePortraitUrl,
  uiText, useWindowLocale, useWindowQuery, useWindowRuntimeEpoch, type WindowCommandResult,
} from "../components/index.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";
import { usePortraitManifest } from "../windows/character/use_portrait_manifest.js";

export const overlay: OverlayMeta = { id: "event_modal", zLayer: "z7" };

const HEADER_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", padding: "1px 7px", borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
  textTransform: "uppercase", letterSpacing: "0.06em",
};

const SPEAKER_TAG_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", alignSelf: "flex-start", padding: "1px 7px", borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700, marginBottom: 4,
};

type ResolveEventChoiceWire = Extract<Command, { kind: "resolve_event_choice" }>;

/** Builds the canonical `resolve_event_choice` wire command (`T-109`). */
export function buildResolveEventChoiceCommand(
  eventId: string,
  choiceId: string,
  opts: { readonly useCheckTalisman: boolean; readonly prepPreset: "foreseen" | "ambush" },
): Command {
  const cmd: ResolveEventChoiceWire = {
    kind: "resolve_event_choice",
    event_id: eventId,
    choice_id: choiceId,
    use_check_talisman: opts.useCheckTalisman,
    prep_preset: opts.prepPreset,
  };
  return cmd;
}

function EventDialogueModal({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const { openOverlay, activeOverlays } = useSimSession();
  const activeOverlaysRef = useRef(activeOverlays);
  activeOverlaysRef.current = activeOverlays;
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const [busy, setBusy] = useState(false);
  const busyRef = useRef(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [failedPortraitUrl, setFailedPortraitUrl] = useState<string | null>(null);
  const [failedSpeakerUrl, setFailedSpeakerUrl] = useState<string | null>(null);
  const manifest = usePortraitManifest();
  const [useCheckTalisman, setUseCheckTalisman] = useState(false);
  const [prepPreset, setPrepPreset] = useState<"foreseen" | "ambush">("foreseen");
  const [minimized, setMinimized] = useState(false);
  const [armedChoiceId, setArmedChoiceId] = useState<string | null>(null);
  const [armedMercyAction, setArmedMercyAction] = useState<string | null>(null);

  const seasonSummary = isSeasonSummaryPayload(payload) ? payload : null;
  const overridePayload = isPendingModalPayload(payload) ? payload : null;
  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal", { kind: "pending_modal" }, seasonSummary === null && overridePayload === null,
  );

  const activePayload: PendingModalPayload = overridePayload ?? query.data?.payload ?? { kind: "none" };
  const payloadIdentity =
    seasonSummary !== null ? `season:${seasonSummary.seasonLabel}`
      : activePayload.kind === "event" ? `event:${activePayload.event_id}`
        : activePayload.kind === "mercy" ? `mercy:${activePayload.fight_id}`
          : activePayload.kind;

  useEffect(() => {
    setMinimized(false);
    setArmedChoiceId(null);
    setArmedMercyAction(null);
    setUseCheckTalisman(false);
    setStatus(null);
    setFailedPortraitUrl(null);
    setFailedSpeakerUrl(null);
  }, [payloadIdentity, worldResetEpoch]);

  const isBlockingCard =
    seasonSummary === null &&
    (activePayload.kind === "event" || activePayload.kind === "mercy" || activePayload.kind === "perk_picker" || activePayload.kind === "life_over");
  const canMinimize = isBlockingCard && activePayload.kind !== "life_over";
  const effectiveMinimized = minimized && canMinimize;

  const validArmedChoiceId =
    activePayload.kind === "event" &&
    armedChoiceId !== null &&
    activePayload.choices.some((c, i) => !c.disabled && resolveWireChoiceId(c.choice_id, i) === armedChoiceId)
      ? armedChoiceId
      : null;
  const validArmedMercyAction =
    activePayload.kind === "mercy" &&
    armedMercyAction !== null &&
    activePayload.options.includes(armedMercyAction)
      ? armedMercyAction
      : null;

  useEffect(() => {
    if (armedChoiceId !== null && validArmedChoiceId === null) setArmedChoiceId(null);
    if (armedMercyAction !== null && validArmedMercyAction === null) setArmedMercyAction(null);
  }, [armedChoiceId, armedMercyAction, validArmedChoiceId, validArmedMercyAction]);

  const talismanAid = activePayload.kind === "event" ? resolveEventTalismanAid(activePayload) : null;
  const effectiveUseTalisman = (talismanAid?.available ?? false) && useCheckTalisman;
  const isConfirming = validArmedChoiceId !== null || validArmedMercyAction !== null;

  useModalFocusTrap(dialogRef, !effectiveMinimized);

  // Sync Peek Map minimize state in layout phase so ShellWindowHosts lifts `inert` synchronously (`RC-W5B6-01`).
  const restoreMinimized = useCallback(() => { closeAllWindowTooltips(); setMinimized(false); }, []);
  const dismissConfirm = useCallback(() => { setArmedChoiceId(null); setArmedMercyAction(null); }, []);
  useModalEscLayer(dismissConfirm, isConfirming && !effectiveMinimized);

  useLayoutEffect(() => {
    setEventModalMinimized(effectiveMinimized, effectiveMinimized ? restoreMinimized : null);
    return () => setEventModalMinimized(false, null);
  }, [effectiveMinimized, restoreMinimized]);

  useEffect(() => {
    if (!isConfirming || effectiveMinimized || typeof window === "undefined") return undefined;
    const onEscCapture = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev)) return;
      if (typeof document !== "undefined" && document.querySelector('[data-testid="settings-modal"], [data-testid="tooltip-layer"]') !== null) return;
      if (isWindowTooltipOpen()) return;
      const overlays = activeOverlaysRef.current;
      const topOverlay = overlays[overlays.length - 1];
      if (topOverlay !== undefined && topOverlay.id !== "event_modal") return;
      dismissConfirm();
      ev.preventDefault();
      ev.stopPropagation();
    };
    window.addEventListener("keydown", onEscCapture, { capture: true });
    return () => window.removeEventListener("keydown", onEscCapture, { capture: true });
  }, [dismissConfirm, effectiveMinimized, isConfirming]);

  // Bubble-phase standalone Escape restore fallback when mounted without `useShellHotkeys` (`RC-W5B6-02`).
  useEffect(() => {
    if (!effectiveMinimized || typeof window === "undefined") return undefined;
    const onEscBubble = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev)) return;
      if (isWindowTooltipOpen() || isCoveredByHigherSurface() || hasOpenModalEscLayer()) return;
      if (typeof document !== "undefined" && document.querySelector('[data-testid="advisor-fold-panel"], [data-testid="observer-watchlist-popover"]') !== null) return;
      ev.preventDefault();
      restoreMinimized();
    };
    window.addEventListener("keydown", onEscBubble);
    return () => window.removeEventListener("keydown", onEscBubble);
  }, [effectiveMinimized, restoreMinimized]);

  const mercyOppId = activePayload.kind === "mercy" ? activePayload.opponent_id : "";
  const oppQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(`mercy_opp:${mercyOppId}`, { kind: "character_detail", person_id: mercyOppId }, mercyOppId.length > 0);
  const speakerId = activePayload.kind === "event" ? (activePayload.speaker_id ?? "") : "";
  const speakerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(`event_spk:${speakerId}`, { kind: "character_detail", person_id: speakerId }, speakerId.length > 0);
  const oppDetail = oppQuery.data;
  const spkDetail = speakerQuery.data;
  const speakerDisplayName = activePayload.kind === "event" ? resolveEventSpeakerName(activePayload, spkDetail?.name) : null;
  const bannerUrl = resolveBannerArt(seasonSummary !== null ? "event_road" : inferEventBannerId(activePayload));
  const speakerPortraitRaw =
    activePayload.kind === "event" && speakerId.length > 0
      ? normalizeCastPortraitUrl(resolvePortraitUrl({
          person_id: speakerId, name: speakerDisplayName ?? speakerId, age: spkDetail?.age ?? 0, realm_index: spkDetail?.realm_index ?? 0,
          sect_id: spkDetail?.sect_id ?? null, sect_name: spkDetail?.sect_name ?? null, sex: spkDetail?.sex ?? null, portrait_path: spkDetail?.portrait_path ?? null,
        }, manifest))
      : null;
  const speakerPortraitFailed = speakerId.length > 0 && (speakerPortraitRaw === null || failedSpeakerUrl === speakerPortraitRaw);

  const mercyPortraitRaw =
    activePayload.kind === "mercy"
      ? normalizeCastPortraitUrl(resolvePortraitUrl({
          person_id: activePayload.opponent_id, name: activePayload.opponent_name, age: oppDetail?.age ?? 0, realm_index: oppDetail?.realm_index ?? 0,
          sect_id: oppDetail?.sect_id ?? null, sect_name: oppDetail?.sect_name ?? null, sex: oppDetail?.sex ?? null, portrait_path: oppDetail?.portrait_path ?? null,
        }, manifest)) ?? "/assets/icons/ui/win_character.png"
      : "/assets/icons/ui/win_character.png";
  const mercyPortraitFailed = activePayload.kind === "mercy" && failedPortraitUrl === mercyPortraitRaw;

  const { headerEmblemUrl, titleText, badgeText } = resolveEventModalChrome(seasonSummary, activePayload, lang);
  const eventChainBadge =
    activePayload.kind === "event" && Boolean(activePayload.chain_id?.trim())
      ? uiText(lang, "Story Chain", "Chuỗi Cốt Truyện", "剧情连环")
      : null;
  const showPrepBar = activePayload.kind === "event" && activePayload.choices.length > 0;

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: string,
    closeOnOk = false,
    fallbackToast?: string,
  ): Promise<void> => {
    if (busyRef.current) return;
    busyRef.current = true;
    setBusy(true);
    setStatus(null);
    const res = await fn();
    busyRef.current = false;
    setBusy(false);
    setStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (closeOnOk) {
        const cleanToast = formatCleanAckToast(res.message, lang, fallbackToast);
        if (cleanToast.length > 0) {
          window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "notice", title: cleanToast } }));
        }
        onClose();
      }
    } else {
      playUiCue("refusal");
    }
  };
  const runActionRef = useRef(runAction);
  runActionRef.current = runAction;

  const commitEventChoice = useCallback(
    (eventId: string, choiceId: string): void => {
      setArmedChoiceId(null);
      void runActionRef.current(
        () => dispatchWindowCommand(buildResolveEventChoiceCommand(eventId, choiceId, { useCheckTalisman: effectiveUseTalisman, prepPreset })),
        undefined, true, uiText(lang, "Event choice resolved.", "Đã xử lý lựa chọn sự kiện.", "已处理事件抉择。"),
      );
    },
    [effectiveUseTalisman, lang, prepPreset],
  );

  const commitMercyAction = useCallback(
    (fightId: string, opponentName: string, opt: string): void => {
      setArmedMercyAction(null);
      void runActionRef.current(
        () => dispatchWindowCommand({ kind: "choose_mercy", fight_id: fightId, action: opt }),
        opt === "execute" ? "sfx_mercy_execute" : "sfx_mercy_spare",
        true,
        mercyActionFallback(opt, opponentName, lang),
      );
    },
    [lang],
  );

  useEffect(() => {
    if (seasonSummary === null) return undefined;
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.key === "Enter" || ev.key === " ") {
        ev.preventDefault();
        playUiCue("button_click");
        onClose();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, seasonSummary]);

  useEffect(() => {
    if (seasonSummary !== null || effectiveMinimized || isConfirming || (activePayload.kind !== "event" && activePayload.kind !== "mercy") || busy) {
      return undefined;
    }
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.isComposing || ev.keyCode === 229 || ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) return;
      const target = ev.target;
      if (target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement || target instanceof HTMLSelectElement || (target instanceof HTMLElement && target.isContentEditable)) return;
      if (document.querySelector('[data-testid="settings-modal"]') !== null) return;
      const overlays = activeOverlaysRef.current;
      const topOverlay = overlays[overlays.length - 1];
      if (topOverlay !== undefined && topOverlay.id !== "event_modal") return;

      if (activePayload.kind === "mercy") {
        const mercyOpt = resolveMercyOptionForKey(activePayload.options, ev.key);
        if (mercyOpt === null || busyRef.current) return;
        ev.preventDefault();
        if (isLethalMercyAction(mercyOpt)) {
          playUiCue("tab_switch");
          setArmedMercyAction(mercyOpt);
          return;
        }
        commitMercyAction(activePayload.fight_id, activePayload.opponent_name, mercyOpt);
        return;
      }

      const n = Number.parseInt(ev.key, 10);
      if (!Number.isInteger(n) || n < 1 || n > 9) return;
      const ch = activePayload.choices[n - 1];
      if (ch === undefined || ch.disabled || busyRef.current) return;
      ev.preventDefault();
      const wireChoiceId = resolveWireChoiceId(ch.choice_id, n - 1);
      if (isLethalEventChoice(ch)) {
        playUiCue("tab_switch");
        setArmedChoiceId(wireChoiceId);
        return;
      }
      commitEventChoice(activePayload.event_id, wireChoiceId);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [activePayload, busy, commitEventChoice, commitMercyAction, effectiveMinimized, isConfirming, seasonSummary]);

  if (effectiveMinimized) {
    return (
      <EventMinimizedPill title={titleText} emblemUrl={headerEmblemUrl} badgeText={badgeText} lang={lang} onRestore={restoreMinimized} />
    );
  }

  const sceneSlot = (
    <div style={{ position: "relative", height: 120, overflow: "hidden" }}>
      <img src={bannerUrl} alt={titleText} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
      <div aria-hidden="true" style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 62%, var(--ttd-ribbon-scrim-end) 100%)", pointerEvents: "none" }} />
    </div>
  );

  const headerBadges = (
    <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
      {badgeText !== null && <span style={HEADER_PILL_STYLE}>{badgeText}</span>}
      {eventChainBadge !== null && (
        <span style={{ ...HEADER_PILL_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)" }} data-testid="event-chain-badge">
          {eventChainBadge}
        </span>
      )}
    </span>
  );

  const minimizeTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:event:minimize",
    inlineFallback: buildInlineTooltip(
      "ui:event:minimize",
      uiText(lang, "Peek Map (Minimize)", "Xem Bản Đồ (Thu gọn)", "查看地图（最小化）"),
      uiText(lang, "Temporarily minimize this event into a floating pill so you can inspect the map and HUD before deciding.", "Thu gọn sự kiện thành thanh nổi để xem bản đồ và thông số trước khi quyết định.", "暂将事件最小化为悬浮条，便于决策前查看地图与界面。"),
    ),
  });

  const headerRight = isBlockingCard ? (
    <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
      {canMinimize && (
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => { closeAllWindowTooltips(); playUiCue("tab_switch"); setArmedChoiceId(null); setArmedMercyAction(null); setMinimized(true); }}
          data-testid="btn-event-minimize"
          {...minimizeTip}
        >
          {uiText(lang, "Peek Map", "Xem bản đồ", "查看地图")}
        </button>
      )}
      <button type="button" className="ttd-wood-btn" style={{ padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }} onClick={() => openOverlay("game_menu")} data-testid="btn-event-menu">
        {uiText(lang, "Menu", "Thực đơn", "菜单")}
      </button>
    </span>
  ) : undefined;

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={720}
        maxHeight="calc(100vh - 36px)"
        title={titleText}
        emblemUrl={headerEmblemUrl}
        badges={headerBadges}
        {...(headerRight !== undefined ? { headerRight } : {})}
        sceneSlot={sceneSlot}
        scrimClose={!isBlockingCard}
        {...(!isBlockingCard ? { onClose } : {})}
        closeTestId="btn-event-close"
        testId="overlay-event_modal"
        backdropTestId="overlay-event_modal-backdrop"
        zIndexVar="--ttd-z-event-modal"
      >
        <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -22, bottom: -22, width: 170, height: 170, opacity: 0.06, pointerEvents: "none", objectFit: "contain" }} />

          {status !== null && (
            <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="event-modal-status">
              {status.ok ? (formatCleanAckToast(status.message, lang) || uiText(lang, "Action completed.", "Đã hoàn tất thao tác.", "操作已完成。")) : formatUserCommandError(status, lang)}
            </div>
          )}

          {seasonSummary !== null && <SeasonSummarySection summary={seasonSummary} lang={lang} onClose={onClose} />}
          {seasonSummary === null && query.loading && overridePayload === null && activePayload.kind === "none" && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending events...", "Đang kiểm tra sự kiện...", "正在检查待处理事件...")}</div>
          )}
          {seasonSummary === null && overridePayload === null && <QueryErrorNotice query={query} lang={lang} />}

          {seasonSummary === null && (
            <EventAuxPayloadSection
              payload={activePayload}
              loading={query.loading}
              busy={busy}
              lang={lang}
              onClose={onClose}
              onFinalizeSandboxDeath={() => void runAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), undefined, true)}
            />
          )}

          {seasonSummary === null && activePayload.kind === "event" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-event">
              <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
                <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }} data-testid="event-speaker-portrait">
                  {speakerPortraitFailed ? (
                    <PlaceholderArt width={36} height={36} kind="portrait" label="PLACEHOLDER" title={speakerDisplayName ?? speakerId} testId="event-speaker-placeholder" />
                  ) : (
                    <img
                      src={speakerPortraitRaw ?? "/assets/icons/ui/win_character.png"}
                      alt={speakerDisplayName ?? ""}
                      width={28}
                      height={28}
                      onError={() => { if (speakerPortraitRaw !== null) setFailedSpeakerUrl(speakerPortraitRaw); }}
                      style={{ objectFit: "cover", borderRadius: speakerId.length > 0 ? "50%" : 0 }}
                    />
                  )}
                </span>
                <div style={{ ...EVENT_BODY_WELL_STYLE, flex: 1 }}>
                  {speakerDisplayName !== null && (
                    <div style={SPEAKER_TAG_STYLE} data-testid="event-speaker-name">{speakerDisplayName}</div>
                  )}
                  <RichMarkupText markup={activePayload.body_markup} testId="event-body-markup" />
                </div>
              </div>

              {showPrepBar && talismanAid !== null && (
                <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
                  <EventTalismanAidBar aid={talismanAid} armed={effectiveUseTalisman} busy={busy} lang={lang} onToggle={() => setUseCheckTalisman((v) => !v)} />
                  <EventPrepOverrideBar prepPreset={prepPreset} lang={lang} onSelect={setPrepPreset} />
                </div>
              )}

              <span className="ttd-filigree-rule" aria-hidden="true" />
              <EventChoicesList
                payload={activePayload}
                lang={lang}
                busy={busy}
                armedChoiceId={validArmedChoiceId}
                talismanArmedBonus={effectiveUseTalisman ? talismanAid?.bonus ?? null : null}
                onCancelConfirm={dismissConfirm}
                onConfirmChoice={commitEventChoice}
                onClose={onClose}
                onPickChoice={(eventId, choiceId) => {
                  const chosen = activePayload.choices.find((c, i) => resolveWireChoiceId(c.choice_id, i) === choiceId);
                  if (chosen !== undefined && isLethalEventChoice(chosen)) {
                    playUiCue("tab_switch");
                    setArmedChoiceId(choiceId);
                    return;
                  }
                  commitEventChoice(eventId, choiceId);
                }}
              />
            </section>
          )}

          {seasonSummary === null && activePayload.kind === "mercy" && (
            <EventMercySection
              payload={activePayload}
              opponentPortraitUrl={mercyPortraitRaw}
              portraitFailed={mercyPortraitFailed}
              onPortraitError={() => setFailedPortraitUrl(mercyPortraitRaw)}
              opponentSectName={oppDetail?.sect_name ?? null}
              opponentCloseTiesCount={activePayload.target_close_ties ?? oppDetail?.ties.length ?? 0}
              postFightEffects={activePayload.effect_lines ?? []}
              lang={lang}
              busy={busy}
              armedAction={validArmedMercyAction}
              onCancelConfirm={dismissConfirm}
              onConfirmAction={(opt) => commitMercyAction(activePayload.fight_id, activePayload.opponent_name, opt)}
              onChoose={(opt) => {
                if (isLethalMercyAction(opt)) {
                  playUiCue("tab_switch");
                  setArmedMercyAction(opt);
                  return;
                }
                commitMercyAction(activePayload.fight_id, activePayload.opponent_name, opt);
              }}
            />
          )}

          {seasonSummary === null && activePayload.kind === "perk_picker" && (
            <InlinePerkOffers
              payload={activePayload}
              lang={lang}
              busy={busy}
              onClaim={(perkId) =>
                void runAction(
                  () => dispatchWindowCommand({ kind: "commit_perk", perk_id: perkId }),
                  "breakthrough", true, uiText(lang, "Destiny perk claimed.", "Đã nhận cơ duyên khí vận.", "已领取天命特质。"),
                )
              }
            />
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default EventDialogueModal;
