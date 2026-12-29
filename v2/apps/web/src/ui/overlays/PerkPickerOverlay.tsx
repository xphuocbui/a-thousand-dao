/**
 * Auto-registered `perk_picker` Z7 overlay for breakthrough & protagonist perks.
 *
 * 1:1 Song-Ming v1 `perk_picker_overlay.gd` (`V20` M-PK-01):
 * - Wrapped in `<RosewoodModalFrame width={offers.length >= 4 ? 1180 : 1080}>`.
 * - Dark-rosewood `CeremonyBanner` (`34x34` karma emblem + prompt).
 * - Cards feature carved dark-rosewood `CardCrestPlaque` (`48x48` emblem + centered title),
 *   4 brass corners on premier (`rare`/`legendary`) perks, recessed effect pills, and
 *   click-to-select highlight.
 * - Single pinned footer CTA (`Open Game Menu` left + vermilion-seal `Confirm Destiny Perk` right).
 */

import { useRef, useState } from "react";
import type { CharacterView, PendingModalView, PerkOfferDto } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { CUSTOM_TALENT_SPECS } from "./CustomBirthBuilder.js";
import {
  ERROR_NOTICE_STYLE,
  InlineSymbol,
  NOTICE_STYLE,
  RARITY_RIBBON_URL,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatUserCommandError,
  humanizeSlug,
  resolveElementIcon,
  uiText,
  useDocumentColorblind,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";

export const overlay: OverlayMeta = {
  id: "perk_picker",
  zLayer: "z7",
};

interface PerkPayloadShape {
  readonly prompt?: string;
  readonly offers?: readonly PerkOfferDto[];
  readonly resumed?: boolean;
}

const CORNER_URL = "/assets/ui/ornaments/corner_flourish_brass.png";

const PERK_MECHANIC_HINTS: Readonly<Record<string, readonly (readonly [string, string, string])[]>> = {
  dao_cot: [
    ["+12 pp pill breakthrough chance", "+12 điểm % đột phá dùng đan", "服丹破境几率 +12%"],
    ["Scaled by gate factor at Gates 2–3", "Nhân hệ số cửa ải tại Ải 2–3", "于二至三关按关隘系数缩放"],
  ],
  bat_diet_dao_tam: [
    ["Failed breakthroughs lose 0 tu vi", "Đột phá thất bại không mất tu vi", "突破失败不损修为"],
    ["×0.5 heart demon · +10 Dao Heart", "×0.5 tâm ma · +10 Đạo Tâm", "心魔 ×0.5 · 道心 +10"],
  ],
  to_truyen_linh_dien: [
    ["+1 uncapped spirit field plot", "+1 ô linh điền không giới hạn", "额外解锁 +1 灵田药圃"],
    ["+40% herb growth curve bonus", "+40% tốc độ sinh trưởng dược thảo", "灵草生长速度 +40%"],
  ],
  co_ngoc_tan_hon: [
    ["+6 pp pill breakthrough chance", "+6 điểm % đột phá dùng đan", "服丹破境几率 +6%"],
    ["+8 Comprehension & alchemy odds", "+8 Ngộ Tính & tỷ lệ luyện đan", "悟性与炼丹成率 +8"],
  ],
  thien_do_ky_duyen: [
    ["2× fortuitous encounter chance", "2× tỷ lệ gặp kỳ duyên", "奇遇触发几率 ×2"],
    ["1.5× hidden clue discovery", "1.5× phát hiện manh mối ẩn", "隐秘线索发现率 ×1.5"],
  ],
  dan_tam: [
    ["+15 Alchemy Success rating", "+15 chỉ số Luyện Đan Thành Công", "炼丹成功评级 +15"],
    ["+25% consumable pill effect", "+25% dược hiệu đan tiêu hao", "消耗类丹药药效 +25%"],
  ],
  tho_nguyen: [
    ["+20% exact-scale total lifespan", "+20% tổng thọ nguyên chính xác", "总寿元精准提升 +20%"],
    ["Applies across all cultivation realms", "Áp dụng cho mọi cảnh giới", "适用于全部修炼境界"],
  ],
  linh_can_thuan_tinh: [
    ["+8 purity to owned base roots", "+8 độ tinh khiết cho linh căn sẵn có", "已有基础灵根纯度 +8"],
    ["+10% additive cultivation speed", "+10% tốc độ tu luyện cộng dồn", "修炼速度叠加 +10%"],
  ],
};

const REAL_ELEMENT_TOKEN_RE = /(?:^|_)(kim|moc|thuy|hoa|loi|bang|phong|metal|wood|water|fire|earth|lightning|ice|wind)(?:$|_)|(?:^|_)(tho)_(?!nguyen)/i;

function parsePerkPayload(payload: unknown): PerkPayloadShape | null {
  if (typeof payload !== "object" || payload === null) return null;
  const candidate = payload as PerkPayloadShape;
  return Array.isArray(candidate.offers) ? candidate : null;
}

function perkRarityMeta(rarity: string): { readonly border: string; readonly icon: string; readonly premier: boolean } {
  switch (rarity.toLowerCase()) {
    case "legendary":
    case "heaven":
      return { border: "var(--ttd-rarity-4)", icon: "/assets/icons/ui/medallion_realm_power.png", premier: true };
    case "rare":
    case "earth":
      return { border: "var(--ttd-rarity-2)", icon: "/assets/icons/ui/medallion_relic_spark.png", premier: true };
    case "uncommon":
    case "spirit":
      return { border: "var(--ttd-rarity-1)", icon: "/assets/icons/ui/medallion_breakthrough.png", premier: false };
    default:
      return { border: "var(--ttd-sepia-line)", icon: "/assets/icons/ui/badge_star_dao.png", premier: false };
  }
}

function PerkPickerOverlay({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const cardRefsMap = useRef<Map<string, HTMLElement>>(new Map());
  useModalFocusTrap(dialogRef);
  const [selectedId, setSelectedId] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const fallbackPayload = parsePerkPayload(payload);
  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal:perk",
    { kind: "pending_modal" },
    fallbackPayload === null,
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "perk_picker_player",
    { kind: "character_detail", person_id: null },
  );
  const player = playerQuery.data;
  const rolledTalents = CUSTOM_TALENT_SPECS.map((spec) => {
    const stat = player?.stats.find((s) => s.key === spec.id || s.key === `talent_${spec.id}`);
    return { ...spec, value: stat !== undefined ? Math.round(stat.total) : null };
  });
  const heldPerks = (player?.traits ?? []).filter((tr) => tr.category !== "personality");
  const livePerk = query.data?.payload.kind === "perk_picker" ? query.data.payload : null;
  const isResumedPick = livePerk?.resumed === true || fallbackPayload?.resumed === true;
  const prompt = livePerk?.prompt ?? fallbackPayload?.prompt ?? uiText(lang, "Select one destiny perk.", "Chọn một thiên phú mệnh cách.", "选择一项天命特质。");
  const offers: readonly PerkOfferDto[] = livePerk?.offers ?? fallbackPayload?.offers ?? [];

  const handleCommit = async (perkId: string): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "commit_perk", perk_id: perkId });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playGameSfx("sfx_daodo_keystone_awaken");
      onClose();
    } else {
      playUiCue("refusal");
    }
  };

  const hasPendingOffers = offers.length > 0;
  const effectiveSelectedId = offers.some((o) => o.perk_id === selectedId) ? selectedId : "";
  const selectedOffer = offers.find((o) => o.perk_id === effectiveSelectedId) ?? null;
  const isSelectedStub = selectedOffer !== null && /^perk_\d+$/.test(selectedOffer.perk_id);
  const cbMode = useDocumentColorblind();
  const modalWidth = offers.length >= 4 ? 1180 : 1080;

  const footerNode = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10, width: "100%", flexWrap: "wrap" }}>
      <button
        type="button"
        className="ttd-v1-footer-btn"
        onClick={() => openOverlay("game_menu")}
        data-testid="btn-perk-menu"
      >
        {uiText(lang, "Game Menu", "Thực Đơn", "游戏菜单")}
      </button>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {selectedOffer !== null
          ? uiText(lang, `Selected: ${selectedOffer.title}`, `Đã chọn: ${selectedOffer.title}`, `已选：${selectedOffer.title}`)
          : uiText(lang, "Choose a destiny perk card above", "Chọn một thẻ thiên phú phía trên", "请在上方选择一项天命特质")}
      </div>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        style={{ display: "inline-flex", alignItems: "center", gap: 6, padding: "4px 14px", fontWeight: 700 }}
        data-testid={selectedOffer !== null ? `btn-perk-claim-${selectedOffer.perk_id}` : "btn-perk-claim-none"}
        disabled={busyCmd || selectedOffer === null || isSelectedStub}
        onClick={() => { if (selectedOffer !== null) void handleCommit(selectedOffer.perk_id); }}
      >
        <img src="/assets/ui/ornaments/seal_vermilion.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
        <span>{uiText(lang, "Confirm Destiny Perk", "Xác Nhận Thiên Phú", "确认天命特质")}</span>
      </button>
    </div>
  );

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={modalWidth}
        maxWidth="calc(100vw - 28px)"
        maxHeight="calc(100vh - 36px)"
        title={uiText(lang, "Destiny Perk Selection", "Chọn Thiên Phú Mệnh Cách", "选择天命特质")}
        emblemUrl="/assets/ui/ornaments/seal_vermilion.png"
        footer={footerNode}
        scrimClose={!hasPendingOffers}
        {...(!hasPendingOffers ? { onClose } : {})}
        closeTestId="btn-close-perk_picker"
        testId="overlay-perk_picker"
        backdropTestId="overlay-perk_picker-backdrop"
        zIndexVar="--ttd-z-perk-picker"
      >
        <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 11 }}>
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{ position: "absolute", left: "50%", top: "50%", transform: "translate(-50%, -50%)", width: 280, height: 280, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }}
          />

          {/* CeremonyBanner */}
          <div
            style={{
              position: "relative",
              zIndex: 1,
              display: "flex",
              alignItems: "center",
              gap: 10,
              padding: "8px 12px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-header)",
              color: "var(--ttd-gold-text)",
            }}
            data-testid="perk-ceremony-banner"
          >
            <img src="/assets/icons/symbols/sym_karma.png" alt="" width={34} height={34} style={{ objectFit: "contain", flexShrink: 0 }} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", textTransform: "uppercase", letterSpacing: "0.08em", fontWeight: 700 }}>
                {uiText(lang, "Heavenly Mandate Ceremony", "Nghi Thức Ban Thiên Phú", "天命垂赐大典")}
              </div>
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)" }}>{prompt}</div>
            </div>
            {isResumedPick && (
              <span
                data-testid="perk-resumed-banner"
                style={{
                  padding: "2px 7px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
                }}
              >
                {uiText(lang, "Resumed Selection", "Tiếp Tục Lựa Chọn", "继续天命选择")}
              </span>
            )}
          </div>

          {/* Player Rolled Roots, 6-Talent Preview & Held Perks Strip (`perk_picker_overlay.gd:63-128`) */}
          {player !== null && (
            <div
              data-testid="perk-player-profile-strip"
              style={{
                position: "relative", zIndex: 1, display: "flex", flexDirection: "column", gap: 6,
                padding: "7px 10px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-well)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)",
              }}
            >
              <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8 }}>
                <strong>{player.name}</strong>
                <span>{player.realm_name}</span>
                {player.qualified_variant_elems.length > 0 && (
                  <span data-testid="perk-rolled-roots" style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                    <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Roots:", "Linh căn:", "灵根：")}</span>
                    {player.qualified_variant_elems.map((el) => (
                      <span key={el} style={{ display: "inline-flex", alignItems: "center", gap: 2, padding: "0 5px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-row-paper)" }}>
                        <img src={resolveElementIcon(el, cbMode)} alt="" width={12} height={12} />
                        <span>{humanizeSlug(el)}</span>
                      </span>
                    ))}
                  </span>
                )}
              </div>
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }} data-testid="perk-rolled-talents">
                {rolledTalents.map((t) => (
                  <span key={t.id} style={{ display: "inline-flex", alignItems: "center", gap: 3, padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)" }}>
                    <img src={`/assets/icons/ui/tp_${t.id}.png`} alt="" width={12} height={12} />
                    <span>{uiText(lang, t.en, t.vi, t.zh)}: <strong>{t.value ?? "—"}</strong></span>
                  </span>
                ))}
              </div>
              {heldPerks.length > 0 && (
                <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5 }} data-testid="perk-held-list">
                  <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 600 }}>{uiText(lang, "Already Held:", "Đang Sở Hữu:", "已拥有特质：")}</span>
                  {heldPerks.slice(0, 8).map((hp) => (
                    <span key={hp.id} style={{ padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-row-paper)" }}>
                      {hp.name}
                    </span>
                  ))}
                </div>
              )}
            </div>
          )}

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="perk-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {query.loading && offers.length === 0 && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending perk offers...", "Đang kiểm tra thiên phú...", "正在检查待选天命特质...")}</div>
          )}
          {offers.length === 0 && <QueryErrorNotice query={query} lang={lang} />}

          {!query.loading && query.error === null && offers.length === 0 && (
            <div style={{ ...NOTICE_STYLE, position: "relative", zIndex: 1, display: "flex", alignItems: "center", gap: 10 }} data-testid="perk-empty-state">
              <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={28} height={28} />
              <span>
                {uiText(
                  lang,
                  "No pending destiny perk offers right now. Breakthroughs and major milestones trigger new offers.",
                  "Hiện chưa có lượt chọn thiên phú. Đột phá cảnh giới hoặc cột mốc lớn sẽ mở thêm.",
                  "当前暂无待选天命特质，突破境界或达成重大里程碑后将触发。",
                )}
              </span>
            </div>
          )}

          {offers.length > 0 && (
            <div
              role="radiogroup"
              aria-label={uiText(lang, "Destiny Perk Offers", "Danh sách Thiên Phú", "天命特质列表")}
              data-testid="perk-payload-pending"
              style={{
                position: "relative",
                zIndex: 1,
                display: "grid",
                gridTemplateColumns: `repeat(${Math.min(4, Math.max(1, offers.length))}, minmax(0, 1fr))`,
                gap: 12,
              }}
            >
              {offers.map((offer, offerIdx) => {
                const meta = perkRarityMeta(offer.rarity);
                const selected = effectiveSelectedId === offer.perk_id;
                const notes = PERK_MECHANIC_HINTS[offer.perk_id] ?? [];
                const isStubPerkId = /^perk_\d+$/.test(offer.perk_id);
                const hasElementIcon = REAL_ELEMENT_TOKEN_RE.test(offer.perk_id);
                const cardTipProps = createTooltipTriggerProps<HTMLElement>({
                  entityKey: `perk:${offer.perk_id}`,
                  inlineFallback: buildInlineTooltip(
                    `perk:${offer.perk_id}`,
                    `${offer.title} (${humanizeSlug(offer.rarity)})`,
                    [offer.summary, ...notes.map(([en, vi, zh]) => `• ${uiText(lang, en, vi, zh)}`)].join("\n"),
                  ),
                });
                return (
                  <article
                    key={offer.perk_id}
                    ref={(el) => {
                      if (el !== null) cardRefsMap.current.set(offer.perk_id, el);
                      else cardRefsMap.current.delete(offer.perk_id);
                    }}
                    className="ttd-kit-card-framed"
                    role="radio"
                    aria-checked={selected}
                    aria-labelledby={`perk-offer-title-${offer.perk_id}`}
                    tabIndex={selected ? 0 : -1}
                    data-testid={`perk-offer-${offer.perk_id}`}
                    onClick={() => { playUiCue("tab_switch"); setSelectedId(offer.perk_id); }}
                    onMouseEnter={cardTipProps.onMouseEnter}
                    onMouseLeave={cardTipProps.onMouseLeave}
                    onFocus={cardTipProps.onFocus}
                    onBlur={cardTipProps.onBlur}
                    onKeyDown={(ev) => {
                      if (isImeComposingEvent(ev.nativeEvent)) return;
                      if (ev.target !== ev.currentTarget) return;
                      if (ev.key === "Enter" || ev.key === " ") {
                        ev.preventDefault();
                        if (ev.key === "Enter" && selected && !busyCmd && !isStubPerkId) {
                          void handleCommit(offer.perk_id);
                        } else {
                          setSelectedId(offer.perk_id);
                        }
                      } else if (ev.key === "ArrowRight" || ev.key === "ArrowDown") {
                        ev.preventDefault();
                        const next = offers[(offerIdx + 1) % offers.length];
                        if (next !== undefined) {
                          setSelectedId(next.perk_id);
                          cardRefsMap.current.get(next.perk_id)?.focus();
                        }
                      } else if (ev.key === "ArrowLeft" || ev.key === "ArrowUp") {
                        ev.preventDefault();
                        const prev = offers[(offerIdx - 1 + offers.length) % offers.length];
                        if (prev !== undefined) {
                          setSelectedId(prev.perk_id);
                          cardRefsMap.current.get(prev.perk_id)?.focus();
                        }
                      }
                    }}
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 9,
                      padding: 10,
                      borderRadius: 2,
                      border: selected ? "2px solid var(--ttd-crimson-lacquer)" : `1.5px solid ${meta.border}`,
                      backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-card)",
                      boxShadow: selected
                        ? "0 0 0 1px var(--ttd-gold-underline), 0 8px 22px var(--ttd-shadow)"
                        : "0 3px 10px var(--ttd-shadow)",
                      cursor: "pointer",
                    }}
                  >
                    {meta.premier && (
                      <>
                        <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
                        <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tr" />
                        <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-bl" />
                        <img src={CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-br" />
                      </>
                    )}

                    {/* Carved dark-rosewood CardCrestPlaque */}
                    <div
                      style={{
                        display: "flex",
                        flexDirection: "column",
                        alignItems: "center",
                        gap: 6,
                        padding: "10px 8px",
                        borderRadius: 2,
                        border: "1px solid var(--ttd-brass-line)",
                        backgroundColor: "var(--ttd-lacquer-header)",
                        textAlign: "center",
                      }}
                    >
                      <span className="ttd-kit-crest-socket" style={{ width: 48, height: 48, position: "relative" }}>
                        <img src={meta.icon} alt="" width={32} height={32} style={{ objectFit: "contain" }} />
                        {hasElementIcon && (
                          <img src={resolveElementIcon(offer.perk_id, cbMode)} alt="" width={14} height={14} style={{ position: "absolute", right: 1, bottom: 1 }} />
                        )}
                      </span>
                      <strong
                        id={`perk-offer-title-${offer.perk_id}`}
                        className="ttd-heading-on-wood"
                        style={{ color: "var(--ttd-gold-tab)", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", lineHeight: 1.15 }}
                      >
                        {offer.title}
                      </strong>
                      <span
                        className="ttd-rarity-ribbon"
                        style={{
                          fontSize: "var(--ttd-text-xs)",
                          borderColor: meta.border,
                          borderLeftWidth: 3,
                          backgroundColor: meta.border,
                          backgroundImage: `linear-gradient(90deg, var(--ttd-ribbon-scrim-start), var(--ttd-ribbon-scrim-end)), url("${RARITY_RIBBON_URL}")`,
                        }}
                      >
                        {humanizeSlug(offer.rarity)}
                      </span>
                    </div>

                    <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.5 }}>
                      {offer.summary}
                    </p>

                    {notes.length > 0 && (
                      <div style={{ display: "flex", flexDirection: "column", gap: 4, marginTop: "auto" }}>
                        {notes.map(([en, vi, zh], i) => (
                          <div
                            key={`${offer.perk_id}-n-${i}`}
                            style={{
                              padding: "4px 7px",
                              borderRadius: 2,
                              border: "1px solid var(--ttd-parchment-border)",
                              backgroundColor: "var(--ttd-parchment-well)",
                              fontSize: "var(--ttd-text-xs)",
                              color: "var(--ttd-ink-gilt)",
                              fontWeight: 600,
                            }}
                          >
                            {uiText(lang, en, vi, zh)}
                          </div>
                        ))}
                      </div>
                    )}

                    {isStubPerkId && (
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
                        {uiText(lang, "Waiting for canonical perk ID from host.", "Chưa nhận được mã thiên phú chuẩn từ máy chủ.", "等待服务端返回标准特质编号。")}
                      </div>
                    )}

                    <div
                      style={{
                        marginTop: notes.length === 0 ? "auto" : 2,
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "center",
                        gap: 4,
                        fontSize: "var(--ttd-text-xs)",
                        fontWeight: 700,
                        color: selected ? "var(--ttd-crimson-lacquer)" : "var(--ttd-ink-muted)",
                      }}
                    >
                      {selected ? (
                        <>
                          <InlineSymbol id="check_done" size={14} />
                          <span>{uiText(lang, "Selected", "Đang chọn", "已选中")}</span>
                        </>
                      ) : (
                        <span>{uiText(lang, "Click to select", "Nhấp để chọn", "点击选择")}</span>
                      )}
                    </div>
                  </article>
                );
              })}
            </div>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default PerkPickerOverlay;
