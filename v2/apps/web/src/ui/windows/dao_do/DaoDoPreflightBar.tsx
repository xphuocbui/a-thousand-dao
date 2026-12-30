/**
 * Compact live `<BuildPreflightStrip />` mounted inside `DaoDoScreen` (`T-012`).
 *
 * Queries `character_detail` via `useWindowQuery` (automatically refreshed on `sim` revision
 * bumps after Đạo Đồ allocations, respecs, masteries, side-trees, and Ways) and renders
 * zero output when no preflight payload is present.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero unsafe casts, LF only.
 */

import { useMemo } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { BuildPreflightStrip } from "../../components/BuildPreflightStrip.js";
import { getWindowL10n, useWindowQuery } from "../../components/window_runtime.js";
import { buildPreflightBadgeItems } from "../character/build_preflight_mapper.js";

export interface DaoDoPreflightBarProps {
  readonly subjectPersonId: string | null;
  readonly locale: SupportedUiLocale;
  readonly enabled?: boolean;
}

/** Live compact build preflight bar rendered beneath the Đạo Đồ toolbar. */
export function DaoDoPreflightBar({
  subjectPersonId,
  locale,
  enabled = true,
}: DaoDoPreflightBarProps) {
  const l10n = getWindowL10n();
  const charQ = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "dao_preflight",
    { kind: "character_detail", person_id: subjectPersonId },
    enabled,
  );
  const preflight = charQ.data?.preflight ?? null;
  const items = useMemo(
    () =>
      preflight !== null
        ? buildPreflightBadgeItems(preflight, locale).map((item) => {
            // Already on Đạo Đồ: render dao_do-targeted items as non-interactive badges.
            if (item.targetKind !== "dao_do") return item;
            const { targetKind: _k, targetSubject: _s, targetSection: _sec, ...rest } = item;
            return rest;
          })
        : [],
    [locale, preflight],
  );

  if (preflight === null || items.length === 0) return null;

  return (
    <div className="dao-preflight-bar" data-testid="dao-preflight-bar">
      <BuildPreflightStrip
        title={trUiText(locale, "Build Pre-Flight", "Kiểm Tra Bộ Kỹ Năng", "构筑战前检查", l10n)}
        items={items}
        lang={locale}
        compact
        maxVisible={4}
        testId="dao-build-preflight"
      />
    </div>
  );
}
