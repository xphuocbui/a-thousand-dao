/** Resolves a ward id, recipe style or element to one of the 10 canonical ward looks. */

import { normalizeLivingElement, type CanonicalElement, type WardLookKey } from "./living_palette.js";

const ELEMENT_DEFAULT_WARD: Readonly<Record<CanonicalElement, WardLookKey>> = {
  kim: "brass_bell", moc: "jade_lotus", thuy: "porcelain", hoa: "flame",
  tho: "earth", bang: "frost_aegis", loi: "talisman", phong: "hex_cloud",
  quang: "brass_bell", am: "obsidian", hon_don: "obsidian", huyet: "flame", phys: "porcelain",
};

const KNOWN_WARD_HINTS: Readonly<Record<string, WardLookKey>> = {
  brass_bell: "brass_bell", bell: "brass_bell", golden_bell: "brass_bell",
  jade_lotus: "jade_lotus", lotus: "jade_lotus",
  obsidian: "obsidian", void: "obsidian", shadow: "obsidian",
  earth: "earth", mountain: "earth", stone: "earth",
  flame: "flame", fire: "flame", phoenix: "flame",
  talisman: "talisman", vajra: "talisman", seal: "talisman",
  hex_cloud: "hex_cloud", cloud: "hex_cloud", hex: "hex_cloud",
  sword: "sword", blade: "sword", sword_screen: "sword",
  frost_aegis: "frost_aegis", frost: "frost_aegis", ice: "frost_aegis",
  porcelain: "porcelain", spirit_barrier: "porcelain",
};

/** Matches an explicit ward style hint alias (returns `null` when unrecognized). */
export function matchWardStyleHint(hint: string | null | undefined): WardLookKey | null {
  const key = (hint ?? "").trim().toLowerCase().replace(/[-\s]+/g, "_");
  if (key.length === 0) return null;
  const exact = KNOWN_WARD_HINTS[key];
  if (exact !== undefined) return exact;
  for (const [alias, look] of Object.entries(KNOWN_WARD_HINTS)) {
    if (key.includes(alias)) return look;
  }
  return null;
}

/** Resolves a canonical `WardLookKey` from an explicit `wardStyleHint` or element fallback. */
export function resolveWardStyle(
  hint: string | null | undefined,
  element?: string | null,
): WardLookKey {
  const matched = matchWardStyleHint(hint);
  if (matched !== null) return matched;
  if (element !== null && element !== undefined && element.trim().length > 0) {
    return ELEMENT_DEFAULT_WARD[normalizeLivingElement(element)];
  }
  return "porcelain";
}
