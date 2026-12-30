/**
 * v1 `TribulationHeroBanner` (`V19` TR-01, TR-03).
 *
 * Scopes `tribulation_storm.png` (`960x220`) strictly inside a clipped banner frame
 * with `48px` FromRealmCrest, `HeroThunderSeal`, centered ConfirmTitle + subtitle,
 * Roman numeral `WaveSealTracker` (`I..IX`), `56px` ToRealmHalo, and 4 brass corners.
 * Eliminates the `4.72x` full-screen purple fog upscale.
 */

import type { RefObject } from "react";
import type { TribulationDetailView } from "@ttd/bridge-types";
import { formatRealm, uiText, type UiLang } from "../../components/index.js";
import {
  TRIBULATION_BADGE_ICON,
  TRIBULATION_SEAL_VERMILION,
  TRIBULATION_STORM_BANNER,
} from "./tribulation_helpers.js";

const REALM_CRESTS = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
] as const;

const ROMAN_WAVES = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"] as const;

function realmCrestUrl(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_CRESTS[idx] ?? REALM_CRESTS[0];
}

export interface TribulationHeroBannerProps {
  readonly data: TribulationDetailView;
  readonly isHeavenlyTribulation: boolean;
  /** The attempt is over and its result is on screen. */
  readonly concluded?: boolean;
  readonly fxStageRef: RefObject<HTMLDivElement | null>;
  readonly onPreviewAura: () => void;
  readonly lang: UiLang;
}

/** Framed storm hero header compositing realms, wave seals, and clipped storm backdrop. */
export function TribulationHeroBanner({
  data,
  isHeavenlyTribulation,
  concluded = false,
  fxStageRef,
  onPreviewAura,
  lang,
}: TribulationHeroBannerProps) {
  const waveCount = isHeavenlyTribulation ? Math.min(9, Math.max(1, data.strike_waves)) : 0;

  return (
    <header
      ref={fxStageRef}
      data-testid="tribulation-header-frame"
      style={{
        position: "relative",
        minHeight: 196,
        width: "100%",
        maxWidth: 1120,
        margin: "0 auto",
        borderRadius: 2,
        overflow: "hidden",
        border: "2px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-lacquer-deep)",
        color: "var(--ttd-gold-text)",
        flexShrink: 0,
      }}
    >
      <img
        src={TRIBULATION_STORM_BANNER}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          inset: 0,
          width: "100%",
          height: "100%",
          objectFit: "cover",
          objectPosition: "50% 42%",
          opacity: 0.72,
          pointerEvents: "none",
        }}
      />
      <div
        style={{
          position: "absolute",
          inset: 0,
          background: "linear-gradient(180deg, var(--ttd-backdrop) 0%, var(--ttd-lacquer-translucent) 100%)",
          pointerEvents: "none",
        }}
      />
      <span className="ttd-kit-corner-tl" aria-hidden="true" />
      <span className="ttd-kit-corner-tr" aria-hidden="true" />
      <span className="ttd-kit-corner-bl" aria-hidden="true" />
      <span className="ttd-kit-corner-br" aria-hidden="true" />

      <div
        style={{
          position: "relative",
          zIndex: 2,
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 16,
          padding: "16px 24px",
        }}
      >
        {/* FromRealmCrest (48px) */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 4, minWidth: 92 }}>
          <span
            style={{
              width: 56,
              height: 56,
              borderRadius: "50%",
              border: "2px solid var(--ttd-brass-line)",
              backgroundColor: "var(--ttd-lacquer-header)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <img src={realmCrestUrl(data.current_realm_index)} alt="" aria-hidden="true" width={48} height={48} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", textAlign: "center" }}>
            {formatRealm(data.current_realm_index, lang)}
          </span>
        </div>

        {/* Center HeroThunderSeal + Title + Subtitle + Roman WaveSealTracker */}
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 6, textAlign: "center" }}>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 8 }}>
            <img src={TRIBULATION_BADGE_ICON} alt="" aria-hidden="true" width={28} height={28} />
            <h2
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-title)",
                fontWeight: 700,
                color: "var(--ttd-gold-tab)",
                letterSpacing: "0.03em",
              }}
            >
              {concluded
                ? uiText(lang, "Heavenly Tribulation — Judgement Given", "Thiên Kiếp — Thiên Ý Đã Định", "天劫渡厄 — 天意已决")
                : isHeavenlyTribulation
                  ? uiText(lang, "Heavenly Tribulation — Attempt Confirmation", "Thiên Kiếp — Xác Nhận Độ Kiếp", "天劫渡厄 — 确认启阵")
                  : uiText(lang, "Major Realm Breakthrough — Attempt Confirmation", "Đột Phá Đại Cảnh Giới — Xác Nhận", "大境界突破 — 确认启阵")}
            </h2>
          </div>

          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)" }}>
            {formatRealm(data.current_realm_index, lang)} → {data.is_peak_realm === true ? uiText(lang, "Ascension", "Phi Thăng", "飞升") : formatRealm(data.target_realm_index, lang)}
            {data.pending && ` · ${uiText(lang, "Reward Pending", "Chờ Nhận Thưởng", "待领天劫奖赏")}`}
            {!data.pending && !concluded && ` · ${uiText(lang, "Preparation Ready", "Sẵn Sàng Độ Phá", "筹备就绪")}`}
          </div>

          {waveCount > 0 ? (
            <div
              data-testid="tribulation-wave-seal-tracker"
              style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 6, flexWrap: "wrap", marginTop: 2 }}
            >
              {ROMAN_WAVES.slice(0, waveCount).map((roman, i) => (
                <span
                  key={roman}
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 3,
                    padding: "2px 7px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-lacquer-header)",
                    color: "var(--ttd-gold-tab)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                  }}
                >
                  <img src={TRIBULATION_SEAL_VERMILION} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ opacity: i < 3 ? 1 : 0.78 }} />
                  {roman}
                </span>
              ))}
            </div>
          ) : (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
              {uiText(
                lang,
                "No lightning waves at this tier — Heavenly Tribulation begins at Golden Core → Nascent Soul.",
                "Chưa giáng thiên lôi ở cảnh giới này — Thiên Kiếp bắt đầu từ Kết Đan → Nguyên Anh.",
                "此境无天雷劫波——雷劫自结丹入元婴方始降临。",
              )}
            </div>
          )}
        </div>

        {/* ToRealmHalo (56px) + Aura Preview */}
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 5, minWidth: 96 }}>
          <span
            style={{
              width: 64,
              height: 64,
              borderRadius: "50%",
              border: "2px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-header)",
              boxShadow: "0 0 14px var(--ttd-kit-inset-brass-glow)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <img src={realmCrestUrl(data.target_realm_index)} alt="" aria-hidden="true" width={56} height={56} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-tribulation-preview-aura"
            onClick={onPreviewAura}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 8px" }}
          >
            {uiText(lang, "Aura Pulse", "Xem Hào Quang", "观灵光")}
          </button>
        </div>
      </div>
    </header>
  );
}
