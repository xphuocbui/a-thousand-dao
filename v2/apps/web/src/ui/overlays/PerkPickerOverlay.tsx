/**
 * Auto-registered `perk_picker` Z7 overlay for breakthrough & protagonist perks.
 *
 * Upgraded to Song-Ming warm parchment matching v1 `perk_picker_overlay.gd`:
 * - `/assets/ui/ornaments/seal_vermilion.png` imperial stamp & Bagua watermark
 * - Painted element/rarity medallions (`medallion_breakthrough`, `medallion_realm_power`,
 *   `medallion_relic_spark`, `badge_star_dao` + `rarity_ribbon_mask.png`)
 * - Concise stat/mechanic preview notes + live `commit_perk` & audio cues.
 * Uses strictly painted art and CSS theme variables.
 */

import { useRef, useState, type CSSProperties } from "react";
import type { PendingModalView, PerkOfferDto } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  ERROR_NOTICE_STYLE,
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

export const overlay: OverlayMeta = {
  id: "perk_picker",
  zLayer: "z7",
};

interface PerkPayloadShape {
  readonly prompt?: string;
  readonly offers?: readonly PerkOfferDto[];
}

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

function perkRarityMeta(rarity: string): { readonly border: string; readonly icon: string } {
  switch (rarity.toLowerCase()) {
    case "legendary":
    case "heaven":
      return { border: "var(--ttd-rarity-4)", icon: "/assets/icons/ui/medallion_realm_power.png" };
    case "rare":
    case "earth":
      return { border: "var(--ttd-rarity-2)", icon: "/assets/icons/ui/medallion_relic_spark.png" };
    case "uncommon":
    case "spirit":
      return { border: "var(--ttd-rarity-1)", icon: "/assets/icons/ui/medallion_breakthrough.png" };
    default:
      return { border: "var(--ttd-sepia-line)", icon: "/assets/icons/ui/badge_star_dao.png" };
  }
}

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: "var(--ttd-z-perk-picker, 75)",
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 14,
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 720,
  maxWidth: "calc(100vw - 28px)",
  maxHeight: "calc(100vh - 36px)",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 18px 42px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
};

function PerkPickerOverlay({ payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const cardRefsMap = useRef<Map<string, HTMLElement>>(new Map());
  useModalFocusTrap(dialogRef);
  const [selectedId, setSelectedId] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal:perk",
    { kind: "pending_modal" },
  );

  const livePerk = query.data?.payload.kind === "perk_picker" ? query.data.payload : null;
  const fallbackPayload = parsePerkPayload(payload);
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
      query.refetch();
      onClose();
    } else {
      playUiCue("refusal");
    }
  };

  const hasPendingOffers = offers.length > 0;
  const effectiveSelectedId = offers.some((o) => o.perk_id === selectedId)
    ? selectedId
    : (offers[0]?.perk_id ?? "");
  const cbMode = useDocumentColorblind();

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={hasPendingOffers ? undefined : onClose}>
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={FRAME_STYLE}
        data-testid="overlay-perk_picker"
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Destiny Perk Picker", "Chọn Thiên Phú", "天命特质选择")}
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Rosewood Header with Vermilion Seal */}
        <div className="ttd-window-header" style={{ padding: "10px 14px", gap: 10 }}>
          <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }}>
            <img src="/assets/ui/ornaments/seal_vermilion.png" alt="" aria-hidden="true" width={28} height={28} style={{ objectFit: "contain" }} />
          </span>
          <div style={{ flex: 1, minWidth: 0 }}>
            <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
              {uiText(lang, "Destiny Perk Selection", "Chọn Thiên Phú Mệnh Cách", "选择天命特质")}
            </h2>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>{prompt}</div>
          </div>
          {hasPendingOffers ? (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => openOverlay("game_menu")}
              data-testid="btn-perk-menu"
            >
              {uiText(lang, "Menu", "Thực đơn", "菜单")}
            </button>
          ) : (
            <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-perk_picker" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
              ×
            </button>
          )}
        </div>

        {/* Warm Parchment Card Grid */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "14px 16px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", left: "50%", top: "50%", transform: "translate(-50%, -50%)", width: 280, height: 280, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 10, objectFit: "contain", opacity: 0.85 }} />

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="perk-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {query.loading && offers.length === 0 && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending perk offers...", "Đang kiểm tra thiên phú...", "正在检查待选天命特质...")}</div>
          )}
          {query.error !== null && offers.length === 0 && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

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
              style={{ position: "relative", zIndex: 1, display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", gap: 10 }}
            >
              {offers.map((offer, offerIdx) => {
                const meta = perkRarityMeta(offer.rarity);
                const selected = effectiveSelectedId === offer.perk_id;
                const notes = PERK_MECHANIC_HINTS[offer.perk_id] ?? [];
                const isStubPerkId = /^perk_\d+$/.test(offer.perk_id);
                const hasElementIcon = REAL_ELEMENT_TOKEN_RE.test(offer.perk_id);
                return (
                  <div
                    key={offer.perk_id}
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 7,
                      padding: 11,
                      borderRadius: 4,
                      border: selected ? "2px solid var(--ttd-crimson-lacquer)" : `1.5px solid ${meta.border}`,
                      backgroundColor: selected ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-card)",
                      boxShadow: selected ? "0 0 0 1px var(--ttd-brass-bright), 0 6px 18px var(--ttd-shadow)" : "0 3px 10px var(--ttd-shadow)",
                    }}
                  >
                    <article
                      ref={(el) => {
                        if (el !== null) cardRefsMap.current.set(offer.perk_id, el);
                        else cardRefsMap.current.delete(offer.perk_id);
                      }}
                      role="radio"
                      aria-checked={selected}
                      aria-labelledby={`perk-offer-title-${offer.perk_id}`}
                      tabIndex={selected ? 0 : -1}
                      data-testid={`perk-offer-${offer.perk_id}`}
                      onClick={() => setSelectedId(offer.perk_id)}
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
                      style={{ display: "flex", flexDirection: "column", gap: 7, flex: 1, cursor: "pointer" }}
                    >
                      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                        <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0, position: "relative" }}>
                          <img src={meta.icon} alt="" width={28} height={28} style={{ objectFit: "contain" }} />
                          {hasElementIcon && (
                            <img src={resolveElementIcon(offer.perk_id, cbMode)} alt="" width={13} height={13} style={{ position: "absolute", right: 1, bottom: 1 }} />
                          )}
                        </span>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <strong id={`perk-offer-title-${offer.perk_id}`} style={{ display: "block", color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", lineHeight: 1.15 }}>
                            {offer.title}
                          </strong>
                          <span
                            className="ttd-rarity-ribbon"
                            style={{
                              marginTop: 3,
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
                      </div>

                      <p style={{ margin: 0, flex: 1, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.45 }}>
                        {offer.summary}
                      </p>

                      {notes.length > 0 && (
                        <ul style={{ margin: 0, paddingLeft: 16, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", display: "flex", flexDirection: "column", gap: 2 }}>
                          {notes.map(([en, vi, zh], i) => (
                            <li key={`${offer.perk_id}-n-${i}`}>{uiText(lang, en, vi, zh)}</li>
                          ))}
                        </ul>
                      )}

                      {isStubPerkId && (
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
                          {uiText(lang, "Waiting for canonical perk ID from host.", "Chưa nhận được mã thiên phú chuẩn từ máy chủ.", "等待服务端返回标准特质编号。")}
                        </div>
                      )}
                    </article>

                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      data-testid={`btn-perk-claim-${offer.perk_id}`}
                      disabled={busyCmd || isStubPerkId}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        void handleCommit(offer.perk_id);
                      }}
                    >
                      {uiText(lang, "Claim Perk", "Nhận Thiên Phú", "领取天命特质")}
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

export default PerkPickerOverlay;
