/**
 * Mounts the Fighter Dossier card on `document.body` (`T-015`): inside the header the fight root and stage
 * clipped it. Placement is measured once per anchor change and window resize (`placeDossierCard`).
 */

import { useLayoutEffect, useRef, useState, type ReactNode, type RefObject } from "react";
import { createPortal } from "react-dom";
import { placeDossierCard } from "./fight_dossier.js";

export interface FighterDossierPortalProps {
  readonly side: "A" | "B";
  readonly anchorRef: RefObject<HTMLElement | null>;
  readonly children: ReactNode;
}

/** Fixed-position, viewport-clamped host for `FighterCardView`. */
export function FighterDossierPortal({ side, anchorRef, children }: FighterDossierPortalProps) {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const [pos, setPos] = useState<{ readonly left: number; readonly top: number } | null>(null);

  useLayoutEffect(() => {
    const place = (): void => {
      const host = hostRef.current;
      const anchor = anchorRef.current;
      if (host === null || anchor === null) return;
      setPos(placeDossierCard(
        anchor.getBoundingClientRect(),
        { width: host.offsetWidth, height: host.offsetHeight },
        { width: window.innerWidth, height: window.innerHeight },
        side,
      ));
    };
    place();
    const observer = typeof ResizeObserver !== "undefined" ? new ResizeObserver(place) : null;
    if (hostRef.current !== null) observer?.observe(hostRef.current);
    window.addEventListener("resize", place);
    return () => {
      observer?.disconnect();
      window.removeEventListener("resize", place);
    };
  }, [anchorRef, side]);

  if (typeof document === "undefined") return null;
  return createPortal(
    <div
      ref={hostRef}
      className="ttd-fight-dossier-host"
      style={{ left: pos?.left ?? 0, top: pos?.top ?? 0, visibility: pos === null ? "hidden" : "visible" }}
    >
      {children}
    </div>,
    document.body,
  );
}
