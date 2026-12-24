/**
 * Bottom-left ornate Rosewood + antique brass Player Portrait Medallion (`01_map.png`).
 *
 * Uses the real v1 portrait manifest resolver (`portrait_resolver.ts`) and real
 * realm portrait frame ornament (`/assets/ui/ornaments/frame_portrait_realm_{0..4}.png`).
 * Clicking opens the left-docked Character parchment window (`C`).
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "../windows/character/portrait_resolver.js";

export interface PlayerPortraitDockProps {
  readonly player: CharacterView | null;
  readonly locale: string;
  readonly onOpenCharacter: () => void;
}

/** Bottom-left player portrait medallion framed in Song-Ming brass & realm filigree. */
export function PlayerPortraitDock({
  player,
  locale,
  onOpenCharacter,
}: PlayerPortraitDockProps) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) {
        setManifest(loaded);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const portraitUrl = player !== null ? resolveCharacterPortraitUrl(player, manifest) : null;
  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const realmIdx = player !== null ? Math.max(0, Math.min(4, Math.trunc(player.realm_index))) : 0;
  const frameUrl = realmFrameOrnamentUrl(realmIdx);
  const displayName =
    player !== null ? player.name : locale === "vi" ? "Tán tu" : "Cultivator";

  return (
    <button
      type="button"
      className="ttd-portrait-dock"
      onClick={onOpenCharacter}
      data-testid="player-portrait-dock"
      aria-label={`${displayName} — ${locale === "vi" ? "Nhân vật (C)" : "Open Character (C)"}`}
      title={
        player !== null
          ? `${player.name} · ${player.realm_name} (C)`
          : locale === "vi"
            ? "Mở Nhân vật (C)"
            : "Open Character (C)"
      }
    >
      <div className="ttd-portrait-frame-box">
        {showImg ? (
          <img
            src={portraitUrl}
            alt={displayName}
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
              background:
                "radial-gradient(circle at 50% 35%, var(--ttd-lacquer-hover), var(--ttd-lacquer-deep))",
            }}
          >
            <img
              src="/assets/icons/ui/win_character.png"
              alt=""
              width={48}
              height={48}
              style={{ objectFit: "contain", opacity: 0.9 }}
            />
          </div>
        )}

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
            objectFit: "fill",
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
            src="/assets/icons/hud/res_cultivation.png"
            alt=""
            width={15}
            height={15}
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
