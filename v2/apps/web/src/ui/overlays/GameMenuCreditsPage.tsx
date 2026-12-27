/**
 * Structured Credits & Third-Party Licenses subpage for `GameMenuOverlay.tsx` (`V20` M-GM-06).
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import { SECTION_STYLE, SECTION_TITLE_STYLE, uiText, type UiLang } from "../components/index.js";

export interface GameMenuCreditsPageProps {
  readonly lang: UiLang;
}

interface LicenseNotice {
  readonly name: string;
  readonly license: string;
  readonly noteEn: string;
  readonly noteVi: string;
  readonly noteZh: string;
}

const LICENSE_NOTICES: readonly LicenseNotice[] = [
  {
    name: "Literata & Cormorant Garamond",
    license: "SIL Open Font License 1.1",
    noteEn: "Primary body and carved heading typography with full Vietnamese diacritics.",
    noteVi: "Phông chữ nội dung và tiêu đề chính hỗ trợ đầy đủ dấu tiếng Việt.",
    noteZh: "正文与雕版标题字体，完整支持拉丁与越南语字符。",
  },
  {
    name: "Noto Serif CJK SC & Noto Symbols 2",
    license: "SIL Open Font License 1.1",
    noteEn: "Subsetted CJK serif glyphs and historical typographic symbols.",
    noteVi: "Bộ chữ Hán Nôm / Hán Tự và ký hiệu cổ điển đã rút gọn.",
    noteZh: "思源宋体子集与古籍符号字形。",
  },
  {
    name: "React, ReactDOM, Three.js & Vite",
    license: "MIT License",
    noteEn: "Interactive shell renderer, WebGL map/Đạo Đồ/combat viewport, and module bundler.",
    noteVi: "Nền tảng giao diện React, đồ họa WebGL bản đồ/Đạo Đồ/đấu pháp và công cụ đóng gói.",
    noteZh: "界面渲染框架、WebGL 地图/道图/斗法视口与构建工具。",
  },
  {
    name: "Rust Simulation Core (serde, rkyv, zstd, wasm-bindgen)",
    license: "Apache-2.0 / MIT Dual License",
    noteEn: "Deterministic grand-strategy simulation engine and TTD2 binary archive format.",
    noteVi: "Lõi mô phỏng đại chiến lược tất định và định dạng tệp lưu TTD2.",
    noteZh: "确定性大战略模拟核心与 TTD2 二进制存档格式。",
  },
];

const CARD_STYLE: CSSProperties = {
  padding: "8px 10px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
  display: "flex",
  flexDirection: "column",
  gap: 3,
};

/** Structured credits and open-source license notices matching v1 `game_menu.gd` credits subpage. */
export function GameMenuCreditsPage({ lang }: GameMenuCreditsPageProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, position: "relative", zIndex: 1 }}>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Ten Thousand Daos (Vạn Đạo)", "Vạn Đạo (Ten Thousand Daos)", "万道长生 (Ten Thousand Daos)")}</span>
        </h3>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.55 }}>
          {uiText(
            lang,
            "Xianxia Grand Strategy & Life Simulation built on a deterministic Rust WASM / N-API simulation core, Three.js WebGLRenderer, and Song-Ming Rosewood visual shell.",
            "Trò chơi mô phỏng tu tiên đại chiến lược xây dựng trên lõi mô phỏng Rust WASM / N-API tất định, Three.js WebGLRenderer và giao diện Song-Ming Rosewood.",
            "基于确定性 Rust WASM / N-API 模拟核心、Three.js WebGLRenderer 与宋明红木界面打造的修仙大战略人生模拟游戏。",
          )}
        </p>
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Third-Party Fonts & Open-Source Notices", "Phông Chữ & Giấy Phép Mã Nguồn Mở", "第三方字体与开源许可声明")}</span>
        </h3>
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {LICENSE_NOTICES.map((item) => (
            <div key={item.name} style={CARD_STYLE}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8, flexWrap: "wrap" }}>
                <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{item.name}</strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>{item.license}</span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.4 }}>
                {uiText(lang, item.noteEn, item.noteVi, item.noteZh)}
              </div>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
