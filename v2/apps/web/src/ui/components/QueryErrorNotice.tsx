/** Shared failure notice for live views: says what failed, whether older data is still shown, and offers Retry. */

import type { ReactNode } from "react";
import { ERROR_NOTICE_STYLE, uiText, type UiLang } from "./panel_styles.js";

/** The parts of a view query the notice reads (`useWindowQuery` results satisfy it). */
export interface QueryErrorSource {
  readonly data: unknown;
  /** Player-facing text, already localized by the query (`formatUserCommandError`); shown as is. */
  readonly error: string | null;
  readonly refetch: () => void;
}

export interface QueryErrorNoticeProps {
  readonly query: QueryErrorSource;
  readonly lang: UiLang;
  readonly testId?: string;
  readonly retryTestId?: string;
  /** Extra actions rendered after Retry (e.g. "Return to Title"). */
  readonly children?: ReactNode;
}

/** Renders nothing while the query is healthy. The caller keeps rendering `query.data` below the notice. */
export function QueryErrorNotice({
  query, lang, testId = "query-error-notice", retryTestId = "btn-query-retry", children,
}: QueryErrorNoticeProps) {
  if (query.error === null) return null;
  const hasData = query.data !== null && query.data !== undefined;
  return (
    <div
      style={{ ...ERROR_NOTICE_STYLE, display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8 }}
      role="alert" data-testid={testId} data-stale={hasData ? "true" : "false"}
    >
      <span style={{ flex: "1 1 180px", minWidth: 0 }}>
        {query.error}
        {hasData && ` ${uiText(lang, "Showing the last loaded data.", "Đang hiển thị dữ liệu tải gần nhất.", "当前显示上次加载的数据。")}`}
      </span>
      <button type="button" className="ttd-wood-btn" data-testid={retryTestId} onClick={query.refetch}>
        {uiText(lang, "Retry", "Thử lại", "重试")}
      </button>
      {children}
    </div>
  );
}
