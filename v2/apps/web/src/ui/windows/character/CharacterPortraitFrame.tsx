/**
 * Realm-framed character portrait card & brass filigree divider shared by
 * `CharacterOverviewTab` (keeps `CharacterOverviewTab.tsx` well under 600 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { warmImageUrls } from "../../components/index.js";
import { CHAR_FILIGREE_STYLE, resolveCharPortraitHeight, type CharLayoutMode } from "./character_styles.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameAperture,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "./portrait_resolver.js";

/** Painted realm-framed character portrait with graceful monogram fallback. */
export function CharacterPortraitFrame({
  data,
  layoutMode = "full",
}: {
  readonly data: CharacterView;
  readonly layoutMode?: CharLayoutMode;
}) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);
  const [frameFailed, setFrameFailed] = useState(false);
  const [portraitReadyUrl, setPortraitReadyUrl] = useState<string | null>(null);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const rawPortraitUrl = resolveCharacterPortraitUrl(
    {
      ...data,
      portrait_path: data.portrait_path ?? null,
      sex: data.sex ?? null,
    },
    manifest,
  );
  const portraitUrl =
    rawPortraitUrl !== null
      ? rawPortraitUrl.replace(/\/portraits\/cast\/([^/?#]+)__p1\.webp(?=($|[?#]))/i, "/portraits/cast/$1.webp")
      : null;
  const frameUrl = realmFrameOrnamentUrl(data.realm_index);

  useEffect(() => {
    setFailedUrl(null);
    setFrameFailed(false);
    void warmImageUrls([portraitUrl, frameUrl]);
  }, [data.person_id, frameUrl, portraitUrl]);

  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const portraitLoaded = showImg && portraitReadyUrl === portraitUrl;
  const monogram = (data.name.trim()[0] ?? "道").toUpperCase();
  const [apL, apT, apR, apB] = realmFrameAperture(data.realm_index);
  const deceasedFilter = !data.alive ? "grayscale(0.82) saturate(0.35) brightness(0.82)" : undefined;
  const portraitHeight = resolveCharPortraitHeight(layoutMode);

  return (
    <div
      style={{
        position: "relative",
        height: portraitHeight,
        width: "auto",
        maxWidth: "100%",
        aspectRatio: "320 / 426",
        margin: "0 auto",
        filter: deceasedFilter,
      }}
      data-testid="character-portrait"
      data-portrait-height={portraitHeight}
    >
      {/* Portrait strictly clipped inside the measured inner aperture so corners never bleed behind ornate crowns/wings. */}
      <div
        style={{
          position: "absolute",
          left: `${(apL * 100).toFixed(2)}%`,
          top: `${(apT * 100).toFixed(2)}%`,
          right: `${((1 - apR) * 100).toFixed(2)}%`,
          bottom: `${((1 - apB) * 100).toFixed(2)}%`,
          overflow: "hidden",
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <div
          style={{
            position: "absolute",
            inset: 0,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            color: "var(--ttd-gold-text)",
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-title)",
            fontWeight: 700,
          }}
          aria-hidden="true"
        >
          {monogram}
        </div>
        {showImg && (
          <img
            src={portraitUrl}
            alt={data.name}
            decoding="sync"
            onLoad={() => setPortraitReadyUrl(portraitUrl)}
            onError={() => setFailedUrl(portraitUrl)}
            style={{
              position: "relative",
              width: "100%",
              height: "100%",
              objectFit: "cover",
              objectPosition: "top center",
              display: "block",
              opacity: portraitLoaded ? 1 : 0,
              transition: "opacity 140ms ease-out",
            }}
          />
        )}
      </div>
      {!frameFailed && (
        <img
          src={frameUrl}
          alt=""
          aria-hidden="true"
          decoding="sync"
          onError={() => setFrameFailed(true)}
          style={{
            position: "absolute",
            inset: 0,
            width: "100%",
            height: "100%",
            objectFit: "contain",
            pointerEvents: "none",
            opacity: 1,
          }}
        />
      )}
    </div>
  );
}

/** Ornamental Song-Ming brass filigree divider strip (`10px` default v1 `FiligreeRule`). */
export function BrassDivider({ height }: { readonly height?: number } = {}) {
  return (
    <hr
      aria-hidden="true"
      style={
        height !== undefined
          ? { ...CHAR_FILIGREE_STYLE, width: "100%", height }
          : { ...CHAR_FILIGREE_STYLE, width: "100%" }
      }
    />
  );
}
