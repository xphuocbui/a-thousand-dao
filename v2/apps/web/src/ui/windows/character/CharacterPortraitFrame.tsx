/**
 * Realm-framed character portrait card & brass filigree divider shared by
 * `CharacterOverviewTab` (keeps `CharacterOverviewTab.tsx` well under 600 LOC).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameAperture,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "./portrait_resolver.js";

/** Painted realm-framed character portrait with graceful monogram fallback. */
export function CharacterPortraitFrame({ data }: { readonly data: CharacterView }) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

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

  const portraitUrl = resolveCharacterPortraitUrl(data, manifest);
  useEffect(() => {
    setFailedUrl(null);
  }, [data.person_id, portraitUrl]);
  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const monogram = (data.name.trim()[0] ?? "道").toUpperCase();
  const [apL, apT, apR, apB] = realmFrameAperture(data.realm_index);
  const deceasedFilter = !data.alive ? "grayscale(0.82) saturate(0.35) brightness(0.82)" : undefined;

  return (
    <div
      style={{
        position: "relative",
        height: 142,
        width: "auto",
        aspectRatio: "320 / 426",
        margin: "0 auto",
        filter: deceasedFilter,
      }}
      data-testid="character-portrait"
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
        {showImg ? (
          <img
            src={portraitUrl}
            alt={data.name}
            onError={() => setFailedUrl(portraitUrl)}
            style={{
              width: "100%",
              height: "100%",
              objectFit: "cover",
              objectPosition: "top center",
              display: "block",
            }}
          />
        ) : (
          <div
            style={{
              width: "100%",
              height: "100%",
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
        )}
      </div>
      <img
        src={realmFrameOrnamentUrl(data.realm_index)}
        alt=""
        aria-hidden="true"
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
    </div>
  );
}

/** Ornamental Song-Ming brass filigree divider strip. */
export function BrassDivider() {
  return (
    <img
      src="/assets/ui/ornaments/divider_brass_filigree.png"
      alt=""
      aria-hidden="true"
      style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.72, display: "block" }}
    />
  );
}
