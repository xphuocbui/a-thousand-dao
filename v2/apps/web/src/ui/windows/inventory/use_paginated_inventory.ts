/**
 * Paginated inventory helper for 8B windows (`RC608-P2-28`).
 *
 * Fetches subsequent pages whenever `InventoryView.total` exceeds the initial page size
 * (e.g. `> 500` or `> 200` items), keying cleanly on `revision`, locale, `category`, and `filter`
 * so late-game inventories never truncate eggs, broods, blueprints, pills, or artifacts.
 */

import { useCallback, useEffect, useMemo, useState } from "react";
import type { InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { fetchWindowView, useWindowLocale } from "../../components/index.js";
import { computeInventoryExtraOffsets } from "./inventory_logic.js";

export { computeInventoryExtraOffsets };

export interface UsePaginatedInventoryOptions {
  readonly firstPageItems: readonly ItemCardDto[] | undefined;
  readonly total: number;
  readonly pageSize: number;
  readonly category: string | null;
  readonly filter?: string | null;
  readonly revision?: number;
  readonly enabled?: boolean;
}

export interface UsePaginatedInventoryResult {
  readonly items: readonly ItemCardDto[];
  readonly loadingExtra: boolean;
  readonly pageError: string | null;
  readonly retryPage: () => void;
}

/** Paginates any `InventoryView` past its first page (`limit`) cleanly without duplicates (`RC8B-P2-10`). */
export function usePaginatedInventory({
  firstPageItems,
  total,
  pageSize,
  category,
  filter = null,
  revision = 0,
  enabled = true,
}: UsePaginatedInventoryOptions): UsePaginatedInventoryResult {
  const lang = useWindowLocale();
  const [extraItems, setExtraItems] = useState<readonly ItemCardDto[]>([]);
  const [loadingExtra, setLoadingExtra] = useState(false);
  const [pageError, setPageError] = useState<string | null>(null);
  const [retryTick, setRetryTick] = useState(0);
  const firstLen = firstPageItems?.length ?? 0;

  const retryPage = useCallback(() => {
    setRetryTick((n) => n + 1);
  }, []);

  useEffect(() => {
    if (!enabled) {
      setExtraItems([]);
      setLoadingExtra(false);
      setPageError(null);
      return undefined;
    }
    const offsets = computeInventoryExtraOffsets(total, pageSize);
    if (offsets.length === 0) {
      setExtraItems([]);
      setLoadingExtra(false);
      setPageError(null);
      return undefined;
    }
    const controller = new AbortController();
    setLoadingExtra(true);
    setPageError(null);
    void Promise.all(
      offsets.map((offset) =>
        fetchWindowView<InventoryView & { readonly kind: "inventory" }>({
          kind: "inventory",
          filter,
          category,
          offset,
          limit: pageSize,
        }, undefined, controller.signal)
          .then((res) => ({ items: res.items, err: null as string | null }))
          .catch((e: unknown) => ({
            items: [] as readonly ItemCardDto[],
            err: e instanceof Error ? e.message : String(e),
          })),
      ),
    ).then((chunks) => {
      if (controller.signal.aborted) return;
      setExtraItems(chunks.flatMap((c) => c.items));
      setPageError(chunks.find((c) => c.err !== null)?.err ?? null);
      setLoadingExtra(false);
    });
    return () => controller.abort();
  }, [category, enabled, filter, firstLen, lang, pageSize, retryTick, revision, total]);

  const items = useMemo<readonly ItemCardDto[]>(() => {
    const base = firstPageItems ?? [];
    if (extraItems.length === 0) return base;
    const seen = new Set<string>(base.map((it) => it.id));
    const merged: ItemCardDto[] = [...base];
    for (const it of extraItems) {
      if (!seen.has(it.id)) {
        seen.add(it.id);
        merged.push(it);
      }
    }
    return merged;
  }, [extraItems, firstPageItems]);

  return { items, loadingExtra, pageError, retryPage };
}
