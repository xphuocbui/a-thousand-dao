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
import { heirloomBlock, type HeirloomBlock } from "./succession_estate.js";

export interface UseSuccessionInventoryResult {
  readonly allInvItems: readonly ExtendedItemCardDto[];
  readonly transferableHeirlooms: readonly ExtendedItemCardDto[];
  readonly blockedHeirlooms: readonly BlockedHeirloom[];
  readonly lockFlagsVerified: boolean;
  readonly invPageError: string | null;
}

/** An item the settlement refuses, with the reason shown to the player. */
export interface BlockedHeirloom {
  readonly item: ExtendedItemCardDto;
  readonly block: HeirloomBlock;
}

/** True when `sim-story/src/succession/estate.rs` can pass `it` on; `reserved` and `is_natal` items can. */
export function isEstateTransferableHeirloom(
  it: ExtendedItemCardDto,
  heirRealmIndex: number | null = null,
): boolean {
  return heirloomBlock(it, heirRealmIndex) === null;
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
  const { transferableHeirlooms, blockedHeirlooms } = useMemo(() => {
    const transferable: ExtendedItemCardDto[] = [];
    const blocked: BlockedHeirloom[] = [];
    for (const item of allInvItems) {
      const block = heirloomBlock(item, heirRealmIndex);
      if (block === null) transferable.push(item);
      else blocked.push({ item, block });
    }
    return { transferableHeirlooms: transferable, blockedHeirlooms: blocked };
  }, [allInvItems, heirRealmIndex]);

  return {
    allInvItems,
    transferableHeirlooms,
    blockedHeirlooms,
    lockFlagsVerified: hasItemLockFlags || allInvItems.length === 0,
    invPageError,
  };
}
