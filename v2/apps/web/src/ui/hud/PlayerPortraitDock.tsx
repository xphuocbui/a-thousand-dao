/**
 * Bottom-left 84x122px framed Rosewood Player Portrait Card (`01_map.png`, `V02` F-13, F-14).
 *
 * Wraps the `76x94px` portrait + `frame_portrait_realm_{0..4}.png` filigree, overlapping
 * circular `26x26px` dark crest badge (`right:-2, bottom:-2`), and flush nested `76x18px`
 * name ribbon inside the `2px` brass-trimmed Rosewood card.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { realmApertureInsetStyle } from "../components/asset_resolvers.js";
import { PlaceholderArt } from "../components/PlaceholderArt.js";
import { formatRealm, type UiLang } from "../components/panel_styles.js";
import { clearWindowSubject } from "../components/window_runtime.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";
import { isCastP1PortraitUrl, normalizeCastPortraitUrl } from "./hud_format.js";
export { normalizeCastPortraitUrl };
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";

const REALM_CREST_SLUGS = [
  "luyen_khi",
  "truc_co",
  "ket_dan",
  "nguyen_anh",
  "hoa_than",
] as const;

export interface PlayerPortraitDockProps {
  readonly player: CharacterView | null;
  readonly locale: string;
  readonly observerMode?: boolean;
  readonly hideVitals?: boolean;
  readonly onOpenCharacter: () => void;
}

/** Bottom-left `84x122px` Rosewood portrait card with flush `76x18px` nameplate. */
export function PlayerPortraitDock({
  player,
  locale,
  observerMode = false,
  hideVitals = false,
  onOpenCharacter,
}: PlayerPortraitDockProps) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [manifestSettled, setManifestSettled] = useState<boolean>(
    () => getCachedPortraitManifest() !== null,
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);
  const [fallbackUrl, setFallbackUrl] = useState<string | null>(null);

  useEffect(() => {
    if (manifest !== null) {
      setManifestSettled(true);
      return undefined;
    }
    let cancelled = false;
    void loadPortraitManifest()
      .then((loaded) => {
        if (!cancelled && loaded !== null) {
          setManifest(loaded);
        }
      })
      .finally(() => {
        if (!cancelled) setManifestSettled(true);
      });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const rawPortraitUrl = player !== null ? resolveCharacterPortraitUrl(player, manifest) : null;
  const portraitUrl = normalizeCastPortraitUrl(rawPortraitUrl);

  useEffect(() => {
    setFailedUrl(null);
    setFallbackUrl(null);
  }, [portraitUrl]);

  const uiLang: UiLang =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  const realmIdx = player !== null ? Math.max(0, Math.min(4, Math.trunc(player.realm_index))) : 0;
  const realmLabel = formatRealm(realmIdx, uiLang);
  const openLabel =
    locale === PSEUDO_LOCALE
      ? pseudoTransform("Open Character (C)")
      : locale === "vi"
        ? "Nhân vật (C)"
        : locale === "zh_CN"
          ? "打开人物 (C)"
          : "Open Character (C)";
  const portraitTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: player?.person_id ?? "ui:hud:portrait",
    inlineFallback: buildInlineTooltip(
      player?.person_id ?? "ui:hud:portrait",
      player?.name ?? "",
      `${realmLabel} — ${openLabel}`,
    ),
    disabled: player === null || observerMode || hideVitals,
    placement: "top-left",
  });

  // Hide mortal portrait card when detached in Observer Mode, post-death Succession, or before world load.
  if (player === null || observerMode || hideVitals) {
    return null;
  }

  const effectiveUrl = fallbackUrl ?? portraitUrl;
  const showImg = effectiveUrl !== null && effectiveUrl !== failedUrl;
  const frameUrl = realmFrameOrnamentUrl(realmIdx);
  const realmSlug = REALM_CREST_SLUGS[realmIdx];
  const realmCrestUrl =
    realmSlug !== undefined
      ? `/assets/icons/symbols/realm_${realmSlug}.png`
      : "/assets/icons/hud/res_cultivation.png";
  const displayName = player.name;

  return (
    <button
      type="button"
      className="ttd-portrait-dock"
      onClick={() => {
        clearWindowSubject("character");
        onOpenCharacter();
      }}
      data-testid="player-portrait-dock"
      aria-label={`${displayName} — ${openLabel}`}
      {...portraitTipProps}
    >
      <div className="ttd-portrait-frame-box">
        <div style={realmApertureInsetStyle(realmIdx)}>
          {showImg ? (
            <img
              src={effectiveUrl}
              alt={displayName}
              onError={() => {
                if (isCastP1PortraitUrl(effectiveUrl)) {
                  setFallbackUrl(normalizeCastPortraitUrl(effectiveUrl));
                } else {
                  setFailedUrl(effectiveUrl);
                }
              }}
              style={{
                width: "100%",
                height: "100%",
                objectFit: "cover",
                objectPosition: "top center",
                display: "block",
                filter: player.alive ? "none" : "grayscale(0.75)",
              }}
            />
          ) : manifestSettled ? (
            <PlaceholderArt
              width={66}
              height={84}
              label="PORTRAIT"
              title={displayName}
              testId="player-portrait-placeholder"
            />
          ) : (
            <div style={{ width: "100%", height: "100%", backgroundColor: "var(--ttd-lacquer-deep)" }} />
          )}
        </div>

        {/* Real v1 realm frame filigree overlay */}
        <img
          src={frameUrl}
          alt=""
          aria-hidden="true"
          style={{
            position: "absolute",
            inset: 0,
            width: "100%",
            height: "100%",
            objectFit: "contain",
            opacity: 1,
            pointerEvents: "none",
          }}
        />

        {/* Circular dark brass realm crest overlapping bottom-right (-2px, -2px) */}
        <div className="ttd-portrait-crest" aria-hidden="true">
          <img
            src={realmCrestUrl}
            alt=""
            width={22}
            height={22}
            style={{ objectFit: "contain" }}
          />
        </div>
      </div>

      <span
        className="ttd-portrait-plaque"
        data-testid="player-portrait-name"
        style={
          displayName.length > 11
            ? {
                fontSize:
                  displayName.length > 15 ? "var(--ttd-text-xs)" : "var(--ttd-text-caption)",
                letterSpacing: "-0.01em",
              }
            : undefined
        }
      >
        {displayName}
      </span>
    </button>
  );
}
