/**
 * Bottom-left ornate Rosewood + antique brass Player Portrait Medallion (`01_map.png`).
 *
 * Uses the real v1 portrait manifest resolver (`portrait_resolver.ts`) and real
 * realm portrait frame ornament (`/assets/ui/ornaments/frame_portrait_realm_{0..4}.png`).
 * Clicking opens the left-docked Character parchment window (`C`).
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { realmApertureInsetStyle } from "../components/asset_resolvers.js";
import { PlaceholderArt } from "../components/PlaceholderArt.js";
import { formatRealm, type UiLang } from "../components/panel_styles.js";
import { clearWindowSubject } from "../components/window_runtime.js";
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

/** Bottom-left player portrait medallion framed in Song-Ming brass & realm filigree. */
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
  const [manifestSettled, setManifestSettled] = useState<boolean>(() => getCachedPortraitManifest() !== null);
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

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

  const portraitUrl = player !== null ? resolveCharacterPortraitUrl(player, manifest) : null;

  useEffect(() => {
    setFailedUrl(null);
  }, [portraitUrl]);

  // Hide mortal portrait dock entirely when detached in Observer Mode, post-death Succession, or before a world loads.
  if (player === null || observerMode || hideVitals) {
    return null;
  }

  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const realmIdx = Math.max(0, Math.min(4, Math.trunc(player.realm_index)));
  const frameUrl = realmFrameOrnamentUrl(realmIdx);
  const realmSlug = REALM_CREST_SLUGS[realmIdx];
  const realmCrestUrl =
    realmSlug !== undefined
      ? `/assets/icons/symbols/realm_${realmSlug}.png`
      : "/assets/icons/hud/res_cultivation.png";
  const uiLang: UiLang =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  const displayName = player.name;
  const realmLabel = formatRealm(realmIdx, uiLang);
  const openLabel =
    locale === PSEUDO_LOCALE
      ? pseudoTransform("Open Character (C)")
      : locale === "vi"
        ? "Nhân vật (C)"
        : locale === "zh_CN"
          ? "打开人物 (C)"
          : "Open Character (C)";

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
      title={`${player.name} · ${realmLabel} (C)`}
    >
      <div
        className="ttd-portrait-frame-box"
        style={{ width: 90, height: 120, aspectRatio: "320 / 426", background: "transparent", border: "none", overflow: "visible" }}
      >
        <div style={realmApertureInsetStyle(realmIdx)}>
          {showImg ? (
            <img
              src={portraitUrl}
              alt={displayName}
              onError={() => setFailedUrl(portraitUrl)}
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
              width={78}
              height={102}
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

        {/* Circular brass realm crest socket overlapping bottom-right */}
        <div
          aria-hidden="true"
          style={{
            position: "absolute",
            right: 2,
            bottom: 2,
            width: 26,
            height: 26,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            backgroundImage: 'url("/assets/ui/topbar/topbar_socket.png")',
            backgroundSize: "100% 100%",
          }}
        >
          <img
            src={realmCrestUrl}
            alt=""
            width={16}
            height={16}
            style={{ objectFit: "contain" }}
          />
        </div>
      </div>

      <span className="ttd-portrait-plaque" data-testid="player-portrait-name">
        {displayName}
      </span>
    </button>
  );
}
