/**
 * Paginated heirloom inventory loader for `succession/route.tsx` (keeps route <= 550 LOC).
 *
 * Surfaces pagination errors instead of silently swallowing them (RC508-P3-21) and tracks
 * whether server item-lock flags (`reserved`/`consigned`/`is_natal`/`is_phu_bao`) are present
 * (RC508-P1-36). Strictly zero raw `#hex` literals.
 */

import { useEffect, useMemo, useState } from "react";
import type { InventoryView } from "@ttd/bridge-types";
import { fetchWindowView, useWindowLocale } from "../../components/window_runtime.js";
import type { ExtendedItemCardDto } from "./SuccessionHeirGrid.js";

export interface UseSuccessionInventoryResult {
  readonly allInvItems: readonly ExtendedItemCardDto[];
  readonly transferableHeirlooms: readonly ExtendedItemCardDto[];
  readonly lockFlagsVerified: boolean;
  readonly invPageError: string | null;
}

const BREAKTHROUGH_TEMPLATE_TOKENS = [
  "truc_co_dan",
  "ngung_nguyen_dan",
  "hoa_anh_dan",
  "hoa_than_dan",
  "pha_canh",
  "breakthrough",
] as const;

/**
 * Matches Rust `sim-story/src/succession/estate.rs:83-102` (`RC8C-P2-13`, `RC15-8C-P1-06`, `IC-W15-M4-01`):
 * excludes `bound`, `lost`, `consigned`, `is_bt`/breakthrough items, `planted` herbs,
 * and `cong_phap`/`manual` items whose `tier > heirRealmIndex + 1`,
 * while permitting `reserved` and `is_natal` items.
 */
export function isEstateTransferableHeirloom(
  it: ExtendedItemCardDto,
  heirRealmIndex: number | null = null,
): boolean {
  if (it.bound || it.consigned || it.lost === true || it.planted === true || it.is_bt === true) {
    return false;
  }
  const tpl = `${it.template_id ?? ""} ${it.kind}`.toLowerCase();
  if (BREAKTHROUGH_TEMPLATE_TOKENS.some((tok) => tpl.includes(tok))) {
    return false;
  }
  const kindLow = it.kind.trim().toLowerCase();
  if (
    (kindLow === "cong_phap" || kindLow === "manual") &&
    heirRealmIndex !== null &&
    typeof it.tier === "number" &&
    Number.isFinite(it.tier) &&
    it.tier > heirRealmIndex + 1
  ) {
    return false;
  }
  return true;
}

/** Paginates inventory beyond 500 items and filters estate-transferable heirloom previews. */
export function useSuccessionInventory(
  firstPageItems: readonly ExtendedItemCardDto[] | undefined,
  total: number,
  revision = 0,
  heirRealmIndex: number | null = null,
): UseSuccessionInventoryResult {
  const lang = useWindowLocale();
  const [extraInvItems, setExtraInvItems] = useState<readonly ExtendedItemCardDto[]>([]);
  const [invPageError, setInvPageError] = useState<string | null>(null);
  const firstLen = firstPageItems?.length ?? 0;

  useEffect(() => {
    if (total <= 500) {
      setExtraInvItems([]);
      setInvPageError(null);
      return undefined;
    }
    const controller = new AbortController();
    setInvPageError(null);
    const pages: number[] = [];
    for (let off = 500; off < total; off += 500) pages.push(off);
    void Promise.all(
      pages.map((offset) =>
        fetchWindowView<InventoryView & { readonly kind: "inventory" }>({
          kind: "inventory",
          filter: null,
          category: null,
          offset,
          limit: 500,
        }, undefined, controller.signal)
          .then((res) => ({ items: res.items as readonly ExtendedItemCardDto[], err: null as string | null }))
          .catch((e: unknown) => ({ items: [] as readonly ExtendedItemCardDto[], err: e instanceof Error ? e.message : String(e) })),
      ),
    ).then((chunks) => {
      if (controller.signal.aborted) return;
      setExtraInvItems(chunks.flatMap((c) => c.items));
      setInvPageError(chunks.find((c) => c.err !== null)?.err ?? null);
    });
    return () => controller.abort();
  }, [total, firstLen, lang, revision]);

  const allInvItems = useMemo<readonly ExtendedItemCardDto[]>(
    () => [...(firstPageItems ?? []), ...extraInvItems],
    [extraInvItems, firstPageItems],
  );
  const hasItemLockFlags = useMemo(
    () =>
      allInvItems.some(
        (it) =>
          typeof it.consigned === "boolean" ||
          typeof it.is_phu_bao === "boolean",
      ),
    [allInvItems],
  );
  const transferableHeirlooms = useMemo(
    () => allInvItems.filter((it) => isEstateTransferableHeirloom(it, heirRealmIndex)),
    [allInvItems, heirRealmIndex],
  );

  return {
    allInvItems,
    transferableHeirlooms,
    lockFlagsVerified: hasItemLockFlags || allInvItems.length === 0,
    invPageError,
  };
}
