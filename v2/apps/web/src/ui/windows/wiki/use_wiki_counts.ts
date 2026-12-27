/**
 * Parallel cached per-category count fetcher for Wiki / Dao Codex (`V14` P0-03, DATA-03).
 *
 * Fires 13 lightweight `limit: 1` RPC calls scoped strictly by `worldResetEpoch:lang`
 * (omitting turn `revision` so static `GameData` counts survive turn ticks, `W21-11-03`).
 */

import { useEffect, useState } from "react";
import type { WikiView } from "@ttd/bridge-types";
import { fetchWindowView } from "../../components/index.js";
import { WIKI_BACKEND_CATEGORIES, type WikiBackendCategory } from "./wiki_helpers.js";

type WikiCategoryCountMap = Partial<Record<WikiBackendCategory, number>>;

const countsCache = new Map<string, WikiCategoryCountMap>();
const grandTotalCache = new Map<string, number>();
let lastWorldEpoch = -1;

export interface WikiCountsState {
  readonly counts: WikiCategoryCountMap;
  readonly grandTotal: number | null;
  readonly loading: boolean;
}

/** Loads & caches per-category entry counts and grand total for the current cache key. */
export function useWikiCounts(cacheKey: string, worldResetEpoch: number): WikiCountsState {
  const [counts, setCounts] = useState<WikiCategoryCountMap>(() => countsCache.get(cacheKey) ?? {});
  const [grandTotal, setGrandTotal] = useState<number | null>(() => grandTotalCache.get(cacheKey) ?? null);
  const [loading, setLoading] = useState<boolean>(() => !countsCache.has(cacheKey));

  useEffect(() => {
    if (lastWorldEpoch !== worldResetEpoch) {
      lastWorldEpoch = worldResetEpoch;
      countsCache.clear();
      grandTotalCache.clear();
      setCounts({});
      setGrandTotal(null);
    }
  }, [worldResetEpoch]);

  useEffect(() => {
    const cachedCounts = countsCache.get(cacheKey);
    const cachedTotal = grandTotalCache.get(cacheKey);
    if (cachedCounts !== undefined && cachedTotal !== undefined) {
      setCounts(cachedCounts);
      setGrandTotal(cachedTotal);
      setLoading(false);
      return undefined;
    }

    let cancelled = false;
    setLoading(true);

    const totalPromise = fetchWindowView<WikiView & { readonly kind: "wiki_index" }>({
      kind: "wiki_index",
      query: null,
      category: null,
      offset: 0,
      limit: 1,
    }).catch(() => null);

    const perCatPromises = WIKI_BACKEND_CATEGORIES.map((category) =>
      fetchWindowView<WikiView & { readonly kind: "wiki_index" }>({
        kind: "wiki_index",
        query: null,
        category,
        offset: 0,
        limit: 1,
      })
        .then((res) => [category, res.total] as const)
        .catch(() => null),
    );

    void Promise.all([totalPromise, ...perCatPromises]).then(([totalRes, ...catResults]) => {
      if (cancelled) return;
      const nextCounts: WikiCategoryCountMap = {};
      let sum = 0;
      for (const item of catResults) {
        if (item !== null) {
          nextCounts[item[0]] = item[1];
          sum += item[1];
        }
      }
      const nextTotal = totalRes !== null && totalRes.total > 0 ? totalRes.total : sum > 0 ? sum : null;
      if (countsCache.size > 32) countsCache.clear();
      if (grandTotalCache.size > 32) grandTotalCache.clear();
      if (Object.keys(nextCounts).length > 0) {
        countsCache.set(cacheKey, nextCounts);
        setCounts(nextCounts);
      }
      if (nextTotal !== null) {
        grandTotalCache.set(cacheKey, nextTotal);
        setGrandTotal(nextTotal);
      }
      setLoading(false);
    });

    return () => {
      cancelled = true;
    };
  }, [cacheKey]);

  return { counts, grandTotal, loading };
}
