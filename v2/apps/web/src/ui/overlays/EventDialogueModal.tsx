/**
 * Auto-registered `event_modal` Z7 overlay (`zLayer: "z7"`).
 *
 * Mirrors v1 `centre_window.gd`:
 * - Narrative events: speaker portrait medallion, chain/hook badges, pre-choice
 *   `EventTalismanBar` & `EventPrepOverrideBar`, choice breakdown tooltips, Way medallions.
 * - Mercy decisions: opponent portrait, post-fight effect lines, dynamic sect/close-ties chips.
 * - Season Summary modal (`quietSeasonMode === "modal"`): non-blocking summary with `Continue` (`Enter`/`Space`).
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, Command, PendingModalPayload, PendingModalView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { normalizeCastPortraitUrl } from "../hud/hud_format.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { EventMercySection } from "./EventMercySection.js";
import { EventChoicesList, InlinePerkOffers } from "./EventModalSections.js";
import {
  formatCleanAckToast,
  inferEventBannerId,
  isPendingModalPayload,
  isSeasonSummaryPayload,
  mercyActionFallback,
  resolveMercyOptionForKey,
  resolveWireChoiceId,
} from "./event_modal_helpers.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  RichMarkupText,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  resolveBannerArt,
  resolvePortraitUrl,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "event_modal",
  zLayer: "z7",
};

const BODY_WELL_STYLE: CSSProperties = {
  minHeight: 100, maxHeight: 360, overflowY: "auto", padding: "11px 13px", borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)",
  fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.6,
};

const HEADER_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", padding: "1px 7px", borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
  textTransform: "uppercase", letterSpacing: "0.06em",
};

const PREP_BAR_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", flexWrap: "wrap", gap: 6, padding: "6px 9px", borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-well)",
  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)",
};

type ResolveEventChoiceWire = Extract<Command, { kind: "resolve_event_choice" }>;

function buildResolveEventChoiceCommand(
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
  const { openOverlay, activeOverlays } = useSimSession();
  const activeOverlaysRef = useRef(activeOverlays);
  activeOverlaysRef.current = activeOverlays;
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const [busy, setBusy] = useState(false);
  const busyRef = useRef(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [failedPortraitUrl, setFailedPortraitUrl] = useState<string | null>(null);
  const [failedSpeakerUrl, setFailedSpeakerUrl] = useState<string | null>(null);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
  const [useCheckTalisman, setUseCheckTalisman] = useState(false);
  const [prepPreset, setPrepPreset] = useState<"foreseen" | "ambush">("foreseen");

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => { if (!cancelled && loaded !== null) setManifest(loaded); });
    return () => { cancelled = true; };
  }, [manifest]);

  const seasonSummary = isSeasonSummaryPayload(payload) ? payload : null;
  const overridePayload = isPendingModalPayload(payload) ? payload : null;
  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>("pending_modal", { kind: "pending_modal" }, seasonSummary === null && overridePayload === null);

  const activePayload: PendingModalPayload = overridePayload ?? query.data?.payload ?? { kind: "none" };
  const mercyOppId = activePayload.kind === "mercy" ? activePayload.opponent_id : "";
  const oppQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(`mercy_opp:${mercyOppId}`, { kind: "character_detail", person_id: mercyOppId }, mercyOppId.length > 0);
  const speakerId = activePayload.kind === "event" ? (activePayload.speaker_id ?? "") : "";
  const speakerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(`event_spk:${speakerId}`, { kind: "character_detail", person_id: speakerId }, speakerId.length > 0);
  const oppDetail = oppQuery.data;
  const spkDetail = speakerQuery.data;
  const bannerUrl = resolveBannerArt(seasonSummary !== null ? "event_road" : inferEventBannerId(activePayload));
  const speakerPortraitRaw =
    activePayload.kind === "event" && speakerId.length > 0
      ? normalizeCastPortraitUrl(resolvePortraitUrl({
          person_id: speakerId, name: spkDetail?.name ?? speakerId, age: spkDetail?.age ?? 0, realm_index: spkDetail?.realm_index ?? 0,
          sect_id: spkDetail?.sect_id ?? null, sect_name: spkDetail?.sect_name ?? null, sex: spkDetail?.sex ?? null, portrait_path: spkDetail?.portrait_path ?? null,
        }, manifest)) ?? "/assets/icons/ui/win_character.png"
      : "/assets/icons/ui/win_character.png";
  const speakerPortraitUrl = failedSpeakerUrl === speakerPortraitRaw ? "/assets/icons/ui/win_character.png" : speakerPortraitRaw;

  const mercyPortraitRaw =
    activePayload.kind === "mercy"
      ? normalizeCastPortraitUrl(
          resolvePortraitUrl(
            {
              person_id: activePayload.opponent_id,
              name: activePayload.opponent_name,
              age: oppDetail?.age ?? 0,
              realm_index: oppDetail?.realm_index ?? 0,
              sect_id: oppDetail?.sect_id ?? null,
              sect_name: oppDetail?.sect_name ?? null,
              sex: oppDetail?.sex ?? null,
              portrait_path: oppDetail?.portrait_path ?? null,
            },
            manifest,
          ),
        ) ?? "/assets/icons/ui/win_character.png"
      : "/assets/icons/ui/win_character.png";

  const opponentPortraitUrl = failedPortraitUrl === mercyPortraitRaw ? "/assets/icons/ui/win_character.png" : mercyPortraitRaw;
  const headerEmblemUrl =
    seasonSummary !== null
      ? "/assets/icons/symbols/sym_time.png"
      : activePayload.kind === "mercy"
        ? "/assets/icons/symbols/sym_karma.png"
        : activePayload.kind === "life_over"
          ? "/assets/icons/ui/badge_memorial_tablet.png"
          : activePayload.kind === "perk_picker"
            ? "/assets/ui/ornaments/seal_vermilion.png"
            : "/assets/icons/ui/seal_thien_dao.png";

  const titleText =
    seasonSummary !== null
      ? (seasonSummary.title ?? uiText(lang, `Season Summary — ${seasonSummary.seasonLabel}`, `Tổng Kết Mùa — ${seasonSummary.seasonLabel}`, `本季总结 — ${seasonSummary.seasonLabel}`))
      : activePayload.kind === "event"
        ? activePayload.title
        : activePayload.kind === "mercy"
          ? uiText(lang, "Mercy Decision", "Định Đoạt Sinh Tử", "生杀决断")
          : activePayload.kind === "perk_picker"
            ? uiText(lang, "Destiny Perk Offer", "Cơ Duyên Khí Vận", "天命特质赐予")
            : activePayload.kind === "life_over"
              ? uiText(lang, "A Life Concludes", "Một Đời Khép Lại", "此生已尽")
              : activePayload.kind === "way_glimpse"
                ? uiText(lang, "Dao Way Glimpse", "Cảm Ngộ Đại Đạo", "大道感悟")
                : activePayload.kind === "tribulation_reward"
                  ? uiText(lang, "Tribulation Reward", "Phần Thưởng Độ Kiếp", "渡劫机缘")
                  : uiText(lang, "Event Ledger", "Nhật Ký Sự Kiện", "事件录");

  const eventChainBadge =
    activePayload.kind === "event" && Boolean(activePayload.chain_id?.trim())
      ? uiText(lang, "Story Chain", "Chuỗi Cốt Truyện", "剧情连环")
      : null;
  const badgeText =
    seasonSummary !== null
      ? uiText(lang, "Quiet Season", "Mùa Yên Tĩnh", "静季纪要")
      : activePayload.kind === "event"
        ? uiText(lang, "Chronicle Event", "Biến Cố", "红尘事变")
        : activePayload.kind === "mercy"
          ? uiText(lang, "Mercy", "Định Đoạt", "裁决")
          : activePayload.kind === "perk_picker"
            ? uiText(lang, "Heavenly Mandate", "Thiên Mệnh", "天命")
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
      } else {
        query.refetch();
      }
    } else {
      playUiCue("refusal");
    }
  };
  const runActionRef = useRef(runAction);
  runActionRef.current = runAction;

  const isBlockingCard =
    seasonSummary === null &&
    (activePayload.kind === "event" || activePayload.kind === "mercy" || activePayload.kind === "perk_picker" || activePayload.kind === "life_over");

  // Season Summary `Enter`/`Space` Continue hotkey (`centre_window.gd:302-336`).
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

  // Scoped `1`-`9` choice hotkeys on Event & Mercy (`M-MC-02`).
  useEffect(() => {
    if (seasonSummary !== null || (activePayload.kind !== "event" && activePayload.kind !== "mercy") || busy) return undefined;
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
        void runActionRef.current(
          () => dispatchWindowCommand({ kind: "choose_mercy", fight_id: activePayload.fight_id, action: mercyOpt }),
          mercyOpt === "execute" ? "sfx_mercy_execute" : "sfx_mercy_spare",
          true,
          mercyActionFallback(mercyOpt, activePayload.opponent_name, lang),
        );
        return;
      }

      const n = Number.parseInt(ev.key, 10);
      if (!Number.isInteger(n) || n < 1 || n > 9) return;
      const ch = activePayload.choices[n - 1];
      if (ch === undefined || ch.disabled || busyRef.current) return;
      ev.preventDefault();
      void runActionRef.current(
        () =>
          dispatchWindowCommand(
            buildResolveEventChoiceCommand(activePayload.event_id, resolveWireChoiceId(ch.choice_id, n - 1), {
              useCheckTalisman,
              prepPreset,
            }),
          ),
        undefined,
        true,
        uiText(lang, "Event choice resolved.", "Đã xử lý lựa chọn sự kiện.", "已处理事件抉择。"),
      );
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [activePayload, busy, lang, onClose, prepPreset, query, seasonSummary, useCheckTalisman]);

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

  const headerRight = isBlockingCard ? (
    <button type="button" className="ttd-wood-btn" style={{ padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }} onClick={() => openOverlay("game_menu")} data-testid="btn-event-menu">
      {uiText(lang, "Menu", "Thực đơn", "菜单")}
    </button>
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

          {seasonSummary !== null && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-season-summary">
              <div style={BODY_WELL_STYLE}>
                {seasonSummary.summaryLines.map((line, i) => (
                  <p key={i} style={{ margin: i === 0 ? 0 : "6px 0 0" }}>{line}</p>
                ))}
              </div>
              <div style={{ display: "flex", justifyContent: "flex-end" }}>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-season-summary-continue" onClick={onClose}>
                  {uiText(lang, "Continue (Enter)", "Tiếp tục (Enter)", "继续 (Enter)")}
                </button>
              </div>
            </section>
          )}

          {seasonSummary === null && query.loading && overridePayload === null && activePayload.kind === "none" && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending events...", "Đang kiểm tra sự kiện...", "正在检查待处理事件...")}</div>
          )}
          {seasonSummary === null && query.error !== null && overridePayload === null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>
          )}

          {seasonSummary === null && activePayload.kind === "none" && !query.loading && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }}>
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
                {uiText(lang, "No pending narrative events, mercy prompts, or perk offers at this moment.", "Hiện không có sự kiện, lựa chọn tha mạng hay cơ duyên chờ xử lý.", "当前无待处理事件、宽恕抉择或天命特质。")}
              </div>
              <div>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
                  {uiText(lang, "Close", "Đóng", "关闭")}
                </button>
              </div>
            </section>
          )}

          {seasonSummary === null && activePayload.kind === "way_glimpse" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-way-glimpse">
              <div style={NOTICE_STYLE}>{uiText(lang, "A Dao Way Glimpse awaits your selection in Đạo Đồ → The Way.", "Cơ duyên cảm ngộ Đại Đạo đang chờ lựa chọn tại Đạo Đồ → Đại Đạo.", "大道感悟正待您于道图 → 大道中抉择。")}</div>
              <div style={FILTER_ROW_STYLE}>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={() => { onClose(); navigateToWindow("dao_do", "", "the_way"); }}>
                  {uiText(lang, "Open Đạo Đồ → The Way", "Mở Đạo Đồ → Đại Đạo", "打开道图 → 大道")}
                </button>
              </div>
            </section>
          )}

          {seasonSummary === null && activePayload.kind === "tribulation_reward" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 8 }} data-testid="event-payload-tribulation-reward">
              <div style={NOTICE_STYLE}>{uiText(lang, "Post-tribulation rewards await selection in the Tribulation sanctuary.", "Phần thưởng sau khi vượt Thiên Kiếp đang chờ chọn tại Thiên Kiếp.", "渡劫后机缘正待您于天劫界面领取。")}</div>
              <div style={FILTER_ROW_STYLE}>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" onClick={() => { onClose(); navigateToWindow("tribulation"); }}>
                  {uiText(lang, "Open Tribulation", "Mở Thiên Kiếp", "打开天劫界面")}
                </button>
              </div>
            </section>
          )}

          {seasonSummary === null && activePayload.kind === "event" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-event">
              <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
                <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }} data-testid="event-speaker-portrait">
                  <img src={speakerPortraitUrl} alt="" width={28} height={28} onError={() => setFailedSpeakerUrl(speakerPortraitRaw)} style={{ objectFit: "cover", borderRadius: speakerId.length > 0 ? "50%" : 0 }} />
                </span>
                <div style={{ ...BODY_WELL_STYLE, flex: 1 }}>
                  <RichMarkupText markup={activePayload.body_markup} testId="event-body-markup" />
                </div>
              </div>

              {showPrepBar && (
                <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
                  <div style={PREP_BAR_STYLE} data-testid="event-talisman-bar">
                    <img src="/assets/icons/ui/win_talismans.png" alt="" width={14} height={14} />
                    <strong>{uiText(lang, "Talisman Aid:", "Phù Trợ:", "符箓辅助：")}</strong>
                    <button type="button" aria-pressed={useCheckTalisman} className={`ttd-wood-btn ${useCheckTalisman ? "ttd-tab-active" : ""}`} data-testid="btn-event-talisman-toggle" onClick={() => { playUiCue("tab_switch"); setUseCheckTalisman((v) => !v); }}>
                      {useCheckTalisman ? uiText(lang, "✓ Armed for check", "✓ Đã chuẩn bị phù", "✓ 已备好辅助符") : uiText(lang, "None armed", "Không dùng", "未启用")}
                    </button>
                  </div>
                  <div style={PREP_BAR_STYLE} data-testid="event-prep-override-bar">
                    <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={14} height={14} />
                    <strong>{uiText(lang, "Combat Formation Prep:", "Trận Đồ Chuẩn Bị:", "斗法阵图预设：")}</strong>
                    {(["foreseen", "ambush"] as const).map((slot) => (
                      <button key={slot} type="button" aria-pressed={prepPreset === slot} className={`ttd-wood-btn ${prepPreset === slot ? "ttd-tab-active" : ""}`} data-testid={`btn-event-prep-${slot}`} onClick={() => { playUiCue("tab_switch"); setPrepPreset(slot); }}>
                        {slot === "foreseen" ? uiText(lang, "Foreseen Preset", "Trận Chuẩn Bị", "有备阵图") : uiText(lang, "Ambush Preset", "Trận Ứng Chiến", "遭遇阵图")}
                      </button>
                    ))}
                  </div>
                </div>
              )}

              <span className="ttd-filigree-rule" aria-hidden="true" />
              <EventChoicesList
                payload={activePayload}
                lang={lang}
                busy={busy}
                onClose={onClose}
                onPickChoice={(eventId, choiceId) =>
                  void runAction(
                    () => dispatchWindowCommand(buildResolveEventChoiceCommand(eventId, choiceId, { useCheckTalisman, prepPreset })),
                    undefined, true, uiText(lang, "Event choice resolved.", "Đã xử lý lựa chọn sự kiện.", "已处理事件抉择。"),
                  )
                }
              />
            </section>
          )}

          {seasonSummary === null && activePayload.kind === "mercy" && (
            <EventMercySection
              payload={activePayload}
              opponentPortraitUrl={opponentPortraitUrl}
              onPortraitError={() => setFailedPortraitUrl(mercyPortraitRaw)}
              opponentSectName={oppDetail?.sect_name ?? null}
              opponentCloseTiesCount={activePayload.target_close_ties ?? oppDetail?.ties.length ?? 0}
              postFightEffects={activePayload.effect_lines ?? []}
              lang={lang}
              busy={busy}
              onChoose={(opt) =>
                void runAction(
                  () => dispatchWindowCommand({ kind: "choose_mercy", fight_id: activePayload.fight_id, action: opt }),
                  opt === "execute" ? "sfx_mercy_execute" : "sfx_mercy_spare",
                  true,
                  mercyActionFallback(opt, activePayload.opponent_name, lang),
                )
              }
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
                  "breakthrough",
                  true,
                  uiText(lang, "Destiny perk claimed.", "Đã nhận cơ duyên khí vận.", "已领取天命特质。"),
                )
              }
            />
          )}

          {seasonSummary === null && activePayload.kind === "life_over" && (
            <section style={{ position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 10 }} data-testid="event-payload-life-over">
              <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 12px", borderRadius: 2, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-delta-neg)" }}>
                <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={30} height={30} />
                <span>{activePayload.person_name}: {activePayload.death_cause}</span>
              </div>
              <div style={FILTER_ROW_STYLE}>
                {activePayload.sandbox_active && (
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "finalize_sandbox_death" }), undefined, true)}>
                    {uiText(lang, "Finalize Sandbox Death", "Kết Thúc Kiếp Sandbox", "结束沙盒身陨")}
                  </button>
                )}
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" onClick={() => { onClose(); navigateToWindow("succession", "", "post_death"); }}>
                  {uiText(lang, "Proceed to Succession", "Chuyển Sang Truyền Thừa", "进入传承界面")}
                </button>
              </div>
            </section>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default EventDialogueModal;
