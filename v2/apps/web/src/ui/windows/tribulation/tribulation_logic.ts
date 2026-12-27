/**
 * Pure zero-JSX Heavenly Tribulation prep & Phá Cảnh Phù logic (`RC608-P1-32`, `RC8B-P3-04`, `IC-X05`).
 */

import type { Command, ItemCardDto, TalismanItemDto, TribulationDetailView } from "@ttd/bridge-types";

/** Canonical breakthrough pill template IDs mapped to their target breakthrough realm index (`RC8B-P3-04`). */
export const BREAKTHROUGH_PILL_TARGET_REALM: Readonly<Record<string, number>> = {
  truc_co_dan: 1,
  ngung_nguyen_dan: 2,
  hoa_anh_dan: 3,
  hoa_than_dan: 4,
};

/** Canonical breakthrough pill template IDs from `assets/data/items_recipes.json`. */
export const BREAKTHROUGH_PILL_IDS: ReadonlySet<string> = new Set(
  Object.keys(BREAKTHROUGH_PILL_TARGET_REALM),
);

function inferPillTargetRealmIndex(
  item: Pick<ItemCardDto, "template_id" | "name"> & { readonly target_realm_index?: number | null },
): number | null {
  if (typeof item.target_realm_index === "number" && Number.isFinite(item.target_realm_index)) {
    return Math.trunc(item.target_realm_index);
  }
  const tpl = (item.template_id ?? "").trim().toLowerCase();
  if (tpl in BREAKTHROUGH_PILL_TARGET_REALM) {
    return BREAKTHROUGH_PILL_TARGET_REALM[tpl] ?? null;
  }
  const nm = item.name.toLowerCase();
  if (nm.includes("trúc cơ đan")) return 1;
  if (nm.includes("ngưng nguyên đan")) return 2;
  if (nm.includes("hóa anh đan")) return 3;
  if (nm.includes("hóa thần đan")) return 4;
  return null;
}

/**
 * Filters an inventory pill list down to actual realm breakthrough pills (`RC8B-P3-04`, `RC15-8B-P1-07`).
 * Excludes reserved, consigned, and zero-quantity stacks so unavailable pills never poison
 * the selector or falsely enable Phá Cảnh Phù.
 * When `targetRealmIndex` is provided, restricts strictly to pills matching that breakthrough realm.
 */
export function filterBreakthroughPills(
  items: readonly (ItemCardDto & { readonly target_realm_index?: number | null })[],
  targetRealmIndex?: number | null,
): readonly ItemCardDto[] {
  const wantRealm =
    typeof targetRealmIndex === "number" && Number.isFinite(targetRealmIndex)
      ? Math.trunc(targetRealmIndex)
      : null;
  return items.filter((it) => {
    if (
      Boolean(it.reserved) ||
      Boolean(it.consigned) ||
      Boolean(it.lost) ||
      (typeof it.qty === "number" && it.qty <= 0)
    ) {
      return false;
    }
    const pillRealm = inferPillTargetRealmIndex(it);
    if (pillRealm === null) return false;
    if (wantRealm !== null && pillRealm !== wantRealm) return false;
    return true;
  });
}

/** Builds the canonical `attempt_breakthrough` command with Cap #23 `burn_life` & `confirm_bare` (`IC-W16-M1-01`). */
export function buildAttemptBreakthroughCommand(
  pillItemId: string,
  useTalisman: boolean,
  burnLife: boolean,
  confirmBare = false,
): Extract<Command, { readonly kind: "attempt_breakthrough" }> {
  const cleanPill = pillItemId.trim();
  return {
    kind: "attempt_breakthrough",
    pill_item_id: cleanPill.length > 0 ? cleanPill : null,
    use_talisman: useTalisman,
    burn_life: burnLife ? true : null,
    confirm_bare: confirmBare ? true : null,
  };
}

/** Computes usable `Phá Cảnh Phù` stack count (`RC608-P1-32`, `IC-X05`). */
export function resolvePhaCanhCount(
  view: Pick<TribulationDetailView, "pha_canh_count"> | null,
  talismans: readonly TalismanItemDto[],
): number {
  if (view !== null && typeof view.pha_canh_count === "number" && Number.isFinite(view.pha_canh_count)) {
    return Math.max(0, Math.trunc(view.pha_canh_count));
  }
  return talismans
    .filter(
      (t) =>
        !t.is_phu_bao &&
        !t.reserved &&
        !t.consigned &&
        t.charges > 0 &&
        (t.template_id ?? "").trim().toLowerCase() === "pha_canh",
    )
    .reduce((sum, t) => sum + Math.max(1, Math.trunc(t.qty)), 0);
}

/** Pure check: Phá Cảnh Phù requires both an owned talisman AND at least one breakthrough pill (`RC608-P1-32`). */
export function canUseTribulationTalisman(phaCanhCount: number, breakthroughPillCount: number): boolean {
  return phaCanhCount > 0 && breakthroughPillCount > 0;
}
