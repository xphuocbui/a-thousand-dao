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
  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const monogram = (data.name.trim()[0] ?? "道").toUpperCase();

  return (
    <div
      style={{
        position: "relative",
        width: "100%",
        aspectRatio: "4 / 5",
        maxHeight: 142,
        borderRadius: 3,
        overflow: "hidden",
        border: "2px solid var(--ttd-sepia-line)",
        backgroundColor: "var(--ttd-lacquer-deep)",
        boxShadow: "0 3px 8px var(--ttd-shadow)",
      }}
      data-testid="character-portrait"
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
            objectPosition: "50% 18%",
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
            fontSize: 32,
            fontWeight: 700,
          }}
          aria-hidden="true"
        >
          {monogram}
        </div>
      )}
      <img
        src={realmFrameOrnamentUrl(data.realm_index)}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          inset: 0,
          width: "100%",
          height: "100%",
          objectFit: "fill",
          pointerEvents: "none",
          opacity: 0.9,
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
