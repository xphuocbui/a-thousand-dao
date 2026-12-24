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

import { useState, type CSSProperties } from "react";
import type { PendingModalView, PerkOfferDto } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  RARITY_RIBBON_URL,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  humanizeSlug,
  resolveElementIcon,
  uiText,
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

const PERK_MECHANIC_HINTS: Readonly<Record<string, readonly (readonly [string, string])[]>> = {
  dao_cot: [
    ["+12 pp pill breakthrough chance", "+12 điểm % đột phá dùng đan"],
    ["Scaled by gate factor at Gates 2–3", "Nhân hệ số cửa ải tại Ải 2–3"],
  ],
  bat_diet_dao_tam: [
    ["Failed breakthroughs lose 0 tu vi", "Đột phá thất bại không mất tu vi"],
    ["×0.5 heart demon · +10 Dao Heart", "×0.5 tâm ma · +10 Đạo Tâm"],
  ],
  to_truyen_linh_dien: [
    ["+1 uncapped spirit field plot", "+1 ô linh điền không giới hạn"],
    ["+40% herb growth curve bonus", "+40% tốc độ sinh trưởng dược thảo"],
  ],
  co_ngoc_tan_hon: [
    ["+6 pp pill breakthrough chance", "+6 điểm % đột phá dùng đan"],
    ["+8 Comprehension & alchemy odds", "+8 Ngộ Tính & tỷ lệ luyện đan"],
  ],
  thien_do_ky_duyen: [
    ["2× fortuitous encounter chance", "2× tỷ lệ gặp kỳ duyên"],
    ["1.5× hidden clue discovery", "1.5× phát hiện manh mối ẩn"],
  ],
  dan_tam: [
    ["+15 Alchemy Success rating", "+15 chỉ số Luyện Đan Thành Công"],
    ["+25% consumable pill effect", "+25% dược hiệu đan tiêu hao"],
  ],
  tho_nguyen: [
    ["+20% exact-scale total lifespan", "+20% tổng thọ nguyên chính xác"],
    ["Applies across all cultivation realms", "Áp dụng cho mọi cảnh giới"],
  ],
  linh_can_thuan_tinh: [
    ["+8 purity to owned base roots", "+8 độ tinh khiết cho linh căn sẵn có"],
    ["+10% additive cultivation speed", "+10% tốc độ tu luyện cộng dồn"],
  ],
};

const REAL_ELEMENT_TOKEN_RE = /(?:^|_)(kim|moc|thuy|hoa|tho|loi|bang|phong|metal|wood|water|fire|earth|lightning|ice|wind)(?:$|_)/i;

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
  zIndex: 75,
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
  const [selectedId, setSelectedId] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<PendingModalView & { readonly kind: "pending_modal" }>(
    "pending_modal:perk",
    { kind: "pending_modal" },
  );

  const livePerk = query.data?.payload.kind === "perk_picker" ? query.data.payload : null;
  const fallbackPayload = parsePerkPayload(payload);
  const prompt = livePerk?.prompt ?? fallbackPayload?.prompt ?? uiText(lang, "Select one destiny perk.", "Chọn một thiên phú mệnh cách.");
  const offers: readonly PerkOfferDto[] = livePerk?.offers ?? fallbackPayload?.offers ?? [];

  const handleCommit = async (perkId: string): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "commit_perk", perk_id: perkId });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playGameSfx("breakthrough");
      query.refetch();
      onClose();
    } else {
      playUiCue("refusal");
    }
  };

  return (
    <div style={BACKDROP_STYLE} data-testid="overlay-perk_picker" role="dialog" aria-modal="true" aria-label={uiText(lang, "Destiny Perk Picker", "Chọn Thiên Phú")} onClick={onClose}>
      <div className="ttd-kit-card-framed" style={FRAME_STYLE} onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Rosewood Header with Vermilion Seal */}
        <div className="ttd-window-header" style={{ padding: "10px 14px", gap: 10 }}>
          <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }}>
            <img src="/assets/ui/ornaments/seal_vermilion.png" alt="Thiên Mệnh" width={28} height={28} style={{ objectFit: "contain" }} />
          </span>
          <div style={{ flex: 1, minWidth: 0 }}>
            <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
              {uiText(lang, "Destiny Perk Selection", "Chọn Thiên Phú Mệnh Cách")}
            </h2>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>{prompt}</div>
          </div>
          <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-perk_picker" aria-label="Close">
            ×
          </button>
        </div>

        {/* Warm Parchment Card Grid */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "14px 16px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", left: "50%", top: "50%", transform: "translate(-50%, -50%)", width: 280, height: 280, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 10, objectFit: "contain", opacity: 0.85 }} />

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="perk-command-status">
              {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
              {cmdStatus.message}
            </div>
          )}

          {query.loading && offers.length === 0 && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Checking pending perk offers...", "Đang kiểm tra thiên phú...")}</div>
          )}
          {query.error !== null && offers.length === 0 && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

          {!query.loading && offers.length === 0 ? (
            <div style={{ ...NOTICE_STYLE, position: "relative", zIndex: 1, display: "flex", alignItems: "center", gap: 10 }} data-testid="perk-empty-state">
              <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={28} height={28} />
              <span>
                {uiText(
                  lang,
                  "No pending destiny perk offers right now. Breakthroughs and major milestones trigger new offers.",
                  "Hiện chưa có lượt chọn thiên phú. Đột phá cảnh giới hoặc cột mốc lớn sẽ mở thêm.",
                )}
              </span>
            </div>
          ) : (
            <div style={{ position: "relative", zIndex: 1, display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", gap: 10 }}>
              {offers.map((offer) => {
                const meta = perkRarityMeta(offer.rarity);
                const selected = selectedId === offer.perk_id;
                const notes = PERK_MECHANIC_HINTS[offer.perk_id] ?? [];
                const isStubPerkId = /^perk_\d+$/.test(offer.perk_id);
                const hasElementIcon = REAL_ELEMENT_TOKEN_RE.test(offer.perk_id);
                return (
                  <article
                    key={offer.perk_id}
                    data-testid={`perk-offer-${offer.perk_id}`}
                    onClick={() => setSelectedId(offer.perk_id)}
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 7,
                      padding: 11,
                      borderRadius: 4,
                      border: selected ? "2px solid var(--ttd-crimson-lacquer)" : `1.5px solid ${meta.border}`,
                      backgroundColor: selected ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-card)",
                      boxShadow: selected ? "0 0 0 1px var(--ttd-brass-bright), 0 6px 18px var(--ttd-shadow)" : "0 3px 10px var(--ttd-shadow)",
                      cursor: "pointer",
                    }}
                  >
                    <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                      <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0, position: "relative" }}>
                        <img src={meta.icon} alt="" width={28} height={28} style={{ objectFit: "contain" }} />
                        {hasElementIcon && (
                          <img src={resolveElementIcon(offer.perk_id)} alt="" width={13} height={13} style={{ position: "absolute", right: 1, bottom: 1 }} />
                        )}
                      </span>
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <strong style={{ display: "block", color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", lineHeight: 1.15 }}>
                          {offer.title}
                        </strong>
                        <span
                          className="ttd-rarity-ribbon"
                          style={{
                            marginTop: 3,
                            fontSize: "var(--ttd-text-xs)",
                            borderColor: meta.border,
                            backgroundImage: `linear-gradient(90deg, ${meta.border}, var(--ttd-lacquer-deep)), url("${RARITY_RIBBON_URL}")`,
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
                        {notes.map(([en, vi], i) => (
                          <li key={`${offer.perk_id}-n-${i}`}>{uiText(lang, en, vi)}</li>
                        ))}
                      </ul>
                    )}

                    {isStubPerkId && (
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
                        {uiText(lang, "Waiting for canonical perk ID from host.", "Chưa nhận được mã thiên phú chuẩn từ máy chủ.")}
                      </div>
                    )}

                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busyCmd || isStubPerkId}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        void handleCommit(offer.perk_id);
                      }}
                    >
                      {uiText(lang, "Claim Perk", "Nhận Thiên Phú")}
                    </button>
                  </article>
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
