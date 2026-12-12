/**
 * Cultivation World Compendium — Shared Shell Runtime (`window.SiteShell`).
 *
 * ============================================================================
 * API CONTRACT (for all Wave 1 & Wave 2 pages)
 * ============================================================================
 * Script load order in every page:
 *   Root (`site/index.html`):
 *     <link rel="stylesheet" href="./assets/theme.css">
 *     <script src="./assets/config.js"></script>
 *     <script src="./assets/shell.js"></script>
 *     <script src="./data/site_meta.js"></script>
 *   Subpage (`site/<section>/index.html`):
 *     <link rel="stylesheet" href="../assets/theme.css">
 *     <script src="../assets/config.js"></script>
 *     <script src="../assets/shell.js"></script>
 *     <script src="../data/site_meta.js"></script>   <!-- optional, powers Ctrl+K -->
 *     <script src="../data/<page>.data.js"></script>
 *
 * Lifecycle:
 *   SiteShell.init({
 *     pageId: "home" | "characters" | "places" | "history" | "dao" | "dao-do" | "codex" | "planner",
 *     titleEn: string,
 *     titleVi: string,
 *     subtitleEn?: string,
 *     subtitleVi?: string,
 *     searchIndex?: Array<SearchEntry>   // optional extra entries for Ctrl+K
 *   })
 *     - Mounts sticky top navigation bar, mobile drawer, global Ctrl+K search modal, and toast host.
 *     - Applies saved theme ("dark" | "light") and language ("en" | "vi").
 *     - Updates <title>, <html lang>, and any DOM elements with data-i18n-en / data-i18n-vi.
 *
 * Language & Theme:
 *   SiteShell.lang()                     -> "en" | "vi"
 *   SiteShell.setLang(lang)              -> sets & persists language, emits CustomEvent("site:langchange", { detail: { lang } })
 *   SiteShell.onLangChange(fn)           -> subscribes fn(lang), returns unsubscribe()
 *   SiteShell.theme()                    -> "dark" | "light"
 *   SiteShell.setTheme(mode)             -> sets & persists theme, emits CustomEvent("site:themechange", { detail: { theme } })
 *   SiteShell.onThemeChange(fn)          -> subscribes fn(theme), returns unsubscribe()
 *   SiteShell.t(en, vi)                  -> returns vi when lang() === "vi" (if non-empty), else en
 *   SiteShell.pick(obj, key?)            -> resolves bilingual { en, vi } objects, or obj[key] + obj[key + "_vi"] / obj[key + "_en"]
 *
 * Media & Formatting:
 *   SiteShell.mediaUrl(relFromAssets)    -> resolves relative to window.SITE_CONFIG (repo or dist)
 *   SiteShell.pageUrl(relFromSiteRoot)   -> resolves relative to site root ("./..." on root, "../..." on subpage)
 *   SiteShell.esc(str)                   -> HTML-safe escaping
 *   SiteShell.norm(str)                  -> diacritic-insensitive lowercase search normalizer (NFD + đ->d)
 *   SiteShell.capFirst(str)              -> Unicode-safe sentence-case capitalization (handles đ -> Đ)
 *   SiteShell.fmtNum(n)                  -> localized number string or "—"
 *   SiteShell.fmtPower(n)                -> compact power string ("1.25M", "450K", "12.4K", "9,800")
 *   SiteShell.copyText(str, btn?, done?) -> copies to clipboard (file:// safe) with optional button feedback / toast
 *   SiteShell.toast(msg)                 -> brief bottom-right notification
 *
 * Game Reference Metadata:
 *   SiteShell.NAV_SECTIONS               -> ordered array of all 8 section definitions
 *   SiteShell.ELEMENT_META               -> map of all 13 elements: { id, en, vi, han, color, isVariant }
 *   SiteShell.elementName(id)            -> localized element label for current lang
 *   SiteShell.elementColor(id)           -> hex color string
 *   SiteShell.REALM_META                 -> array (and .byId map via REALM_BY_ID) of all 5 realms
 *   SiteShell.realmName(idOrIndex)       -> localized realm name
 *   SiteShell.realmStageName(idOrIndex, stageIdx) -> localized stage name
 *
 * URL Hash State:
 *   SiteShell.getHashParams()            -> plain object of decoded #k=v&k2=v2 pairs
 *   SiteShell.setHashParams(obj, opts?)  -> updates location.hash via replaceState (or pushState if opts.push)
 *
 * Cross-Page Link Builders (automatically root- or subpage-relative):
 *   SiteShell.charUrl(id)                -> characters/index.html#id=<id>
 *   SiteShell.placeUrl(id)               -> places/index.html#id=<id>
 *   SiteShell.sectUrl(id)                -> history/index.html#sect=<id>
 *   SiteShell.historyUrl(params?)        -> history/index.html#<params>
 *   SiteShell.daoUrl(id)                 -> dao/index.html#id=<id>
 *   SiteShell.codexUrl(tab, id?)         -> codex/index.html#tab=<tab>[&id=<id>]
 *   SiteShell.daoDoUrl(nodeId?)          -> dao-do/index.html[#node=<nodeId>]
 *   SiteShell.plannerUrl(preset?)        -> planner/index.html[#cast=<id> | #<params>]
 *
 * Global Search, Shortcuts & UX:
 *   SiteShell.openSearch(initialQuery?)  -> opens Ctrl+K modal
 *   SiteShell.closeSearch()              -> closes Ctrl+K modal
 *   SiteShell.registerSearchItems(items) -> appends extra search items to modal index
 *   SiteShell.openShortcuts()            -> opens Keyboard Shortcuts (?) cheat-sheet modal
 *   SiteShell.closeShortcuts()           -> closes Keyboard Shortcuts modal
 *   SiteShell.enhanceImages(root?)       -> applies smooth shimmer + fade-in to lazy images
 * ============================================================================
 */
(function (global) {
  "use strict";

  const STORAGE_LANG = "compendium_lang";
  const STORAGE_THEME = "compendium_theme";
  const STORAGE_CB = "compendium_cb";
  const LEGACY_THEME = "characters_viewer_theme";

  const NAV_SECTIONS = [
    { id: "home", path: "index.html", en: "Home", vi: "Trang Chủ" },
    { id: "characters", path: "characters/index.html", en: "Characters", vi: "Nhân Vật" },
    { id: "places", path: "places/index.html", en: "Places", vi: "Địa Danh" },
    { id: "history", path: "history/index.html", en: "World History", vi: "Thế Giới Sử" },
    { id: "dao", path: "dao/index.html", en: "Đạo Catalogue", vi: "Đạo Lục" },
    { id: "dao-do", path: "dao-do/index.html", en: "Đạo Đồ", vi: "Đạo Đồ" },
    { id: "codex", path: "codex/index.html", en: "Codex", vi: "Bách Khoa" },
    { id: "planner", path: "planner/index.html", en: "Build Planner", vi: "Phối Đồ" }
  ];

  const ELEMENT_META = {
    kim: { id: "kim", en: "Metal", vi: "Kim", han: "金", color: "#8c99aa", isVariant: false },
    moc: { id: "moc", en: "Wood", vi: "Mộc", han: "木", color: "#58a86a", isVariant: false },
    thuy: { id: "thuy", en: "Water", vi: "Thủy", han: "水", color: "#4d8fd6", isVariant: false },
    hoa: { id: "hoa", en: "Fire", vi: "Hỏa", han: "火", color: "#d66045", isVariant: false },
    tho: { id: "tho", en: "Earth", vi: "Thổ", han: "土", color: "#b58b52", isVariant: false },
    phong: { id: "phong", en: "Wind", vi: "Phong", han: "風", color: "#6ac4b1", isVariant: true },
    huyet: { id: "huyet", en: "Blood", vi: "Huyết", han: "血", color: "#c44454", isVariant: true },
    hu_khong: { id: "hu_khong", en: "Void", vi: "Hư Không", han: "虛空", color: "#8c6cd6", isVariant: true },
    loi: { id: "loi", en: "Thunder", vi: "Lôi", han: "雷", color: "#a474e8", isVariant: true },
    am: { id: "am", en: "Darkness", vi: "Ám", han: "暗", color: "#7c82a6", isVariant: true },
    hon_don: { id: "hon_don", en: "Primordial Chaos", vi: "Hỗn Độn", han: "混沌", color: "#c06eb8", isVariant: true },
    quang: { id: "quang", en: "Light", vi: "Quang", han: "光", color: "#e8cf72", isVariant: true },
    bang: { id: "bang", en: "Ice", vi: "Băng", han: "冰", color: "#7ec8e8", isVariant: true }
  };

  const REALM_META = [
    {
      index: 0, id: "luyen_khi", en: "Qi Refining", vi: "Luyện Khí", han: "煉氣",
      stagesEn: ["Early", "Mid", "Late", "Peak"],
      stagesVi: ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],
      color: "#cfc2b2"
    },
    {
      index: 1, id: "truc_co", en: "Foundation Establishment", vi: "Trúc Cơ", han: "築基",
      stagesEn: ["Early", "Mid", "Late", "Peak"],
      stagesVi: ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],
      color: "#5d94bf"
    },
    {
      index: 2, id: "ket_dan", en: "Core Formation", vi: "Kết Đan", han: "結丹",
      stagesEn: ["Early", "Mid", "Late", "Peak"],
      stagesVi: ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],
      color: "#5aa382"
    },
    {
      index: 3, id: "nguyen_anh", en: "Nascent Soul", vi: "Nguyên Anh", han: "元嬰",
      stagesEn: ["Early", "Mid", "Late", "Peak"],
      stagesVi: ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],
      color: "#a37acc"
    },
    {
      index: 4, id: "hoa_than", en: "Deity Transformation", vi: "Hóa Thần", han: "化神",
      stagesEn: ["Early", "Mid", "Late", "Peak"],
      stagesVi: ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],
      color: "#d5a356"
    }
  ];

  const REALM_BY_ID = {};
  for (const r of REALM_META) REALM_BY_ID[r.id] = r;

  const SEARCH_KIND_LABELS = {
    character: { en: "Character", vi: "Nhân Vật" },
    beast: { en: "Spirit Beast", vi: "Linh Thú" },
    sect: { en: "Sect", vi: "Tông Môn" },
    place: { en: "Place", vi: "Địa Danh" },
    region: { en: "Region", vi: "Châu Vực" },
    project: { en: "Great Project", vi: "Đại Công Trình" },
    event: { en: "Chronicle", vi: "Sự Kiện" },
    history: { en: "War", vi: "Đại Chiến" },
    dao: { en: "Đạo Way", vi: "Đạo Lộ" },
    art: { en: "Combat Art", vi: "Chiêu Thức" },
    item: { en: "Artifact", vi: "Pháp Bảo" },
    set: { en: "Gear Set", vi: "Bộ Trang Bị" },
    tech: { en: "Công Pháp", vi: "Công Pháp" },
    formation: { en: "Formation", vi: "Trận Đồ" },
    trait: { en: "Trait", vi: "Đặc Tính" },
    root: { en: "Spirit Root", vi: "Linh Căn" },
    glossary: { en: "Glossary", vi: "Từ Điển" },
    tribulation: { en: "Tribulation Boss", vi: "Thiên Kiếp" },
    keystone: { en: "Keystone", vi: "Đạo Ấn" },
    capability: { en: "Capability", vi: "Năng Lực" }
  };

  const SEARCH_CATEGORIES = [
    { id: "all", en: "All", vi: "Tất cả", kinds: null },
    { id: "characters", en: "Characters", vi: "Nhân Vật", kinds: ["character", "beast"] },
    { id: "places", en: "Places", vi: "Địa Danh", kinds: ["place", "region", "project"] },
    { id: "history", en: "Sects & History", vi: "Tông & Sử", kinds: ["sect", "event", "history"] },
    { id: "dao", en: "Đạo", vi: "Đạo Lộ", kinds: ["dao"] },
    { id: "codex", en: "Codex", vi: "Bách Khoa", kinds: ["art", "item", "set", "tech", "formation", "trait", "root", "glossary", "tribulation"] },
    { id: "dao-do", en: "Đạo Đồ", vi: "Đạo Đồ", kinds: ["keystone", "capability"] }
  ];

  const KIND_TO_CATEGORY = {};
  for (const cat of SEARCH_CATEGORIES) {
    if (cat.kinds) {
      for (const k of cat.kinds) KIND_TO_CATEGORY[k] = cat.id;
    }
  }

  let _opts = {
    pageId: "home",
    titleEn: "Cultivation World Compendium",
    titleVi: "Bách Khoa Tu Tiên",
    subtitleEn: "",
    subtitleVi: ""
  };
  let _lang = "en";
  let _theme = "dark";
  let _cb = "none";
  let _initialized = false;
  let _extraSearchItems = [];
  let _cachedSearchList = null;
  let _searchActiveIdx = 0;
  let _searchMatches = [];
  let _searchCat = "all";
  let _toastTimer = null;
  let _imgObserver = null;

  const SHIMMER_HOST_SELECTOR =
    ".feat-portrait, .gp-art-wrap, .dest-media, .dest-triptych, .dest-codex-slot, " +
    ".portrait-wrap, .place-art, .art-wrap, .card-img, .dossier-portrait, .gp-stage-art";

  function readStorage(key, fallback) {
    try {
      const v = global.localStorage.getItem(key);
      return v != null ? v : fallback;
    } catch (_) {
      return fallback;
    }
  }

  function writeStorage(key, val) {
    try {
      global.localStorage.setItem(key, val);
    } catch (_) {}
  }

  const _shellScriptEl = (typeof document !== "undefined")
    ? (document.currentScript || document.querySelector('script[src*="assets/shell.js"]'))
    : null;
  const _shellScriptSrc = (_shellScriptEl && _shellScriptEl.getAttribute("src")) || "";
  const _earlyIsSubpage = /^\.\.\//.test(_shellScriptSrc);

  function isRootPage() {
    if (_initialized || (_opts && _opts.pageId && _opts.pageId !== "home")) {
      return _opts.pageId === "home";
    }
    return !_earlyIsSubpage;
  }

  function injectFavicon() {
    if (typeof document === "undefined" || !document.head) return;
    if (document.querySelector('link[rel~="icon"]')) return;
    const svg = [
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">',
      '<circle cx="32" cy="32" r="30" fill="#1a1410"/>',
      '<circle cx="32" cy="32" r="28.5" fill="none" stroke="#d5a356" stroke-width="2.2"/>',
      '<circle cx="32" cy="32" r="24" fill="none" stroke="#d5a356" stroke-width="0.9" stroke-opacity="0.65"/>',
      '<text x="32" y="32" dy="0.35em" text-anchor="middle" font-family="serif" font-weight="700" font-size="33" fill="#f0ca82">道</text>',
      '</svg>'
    ].join("");
    const link = document.createElement("link");
    link.rel = "icon";
    link.type = "image/svg+xml";
    link.href = "data:image/svg+xml," + encodeURIComponent(svg);
    document.head.appendChild(link);
  }

  function injectBundleFonts() {
    if (typeof document === "undefined" || !document.head) return;
    if (document.getElementById("siteBundledFonts")) return;
    const literataRegular = mediaUrl("fonts/literata/literata_vf.ttf");
    const literataItalic = mediaUrl("fonts/literata/literata_italic_vf.ttf");
    const cormorant = mediaUrl("fonts/cormorant_garamond/cormorant_garamond_vf.ttf");
    const notoCjk = mediaUrl("fonts/cjk/noto_serif_cjk_subset.otf");
    const style = document.createElement("style");
    style.id = "siteBundledFonts";
    style.textContent = [
      `@font-face {`,
      `  font-family: 'SiteLiterata';`,
      `  font-style: normal;`,
      `  font-weight: 200 900;`,
      `  font-display: swap;`,
      `  src: url('${literataRegular}') format('truetype');`,
      `}`,
      `@font-face {`,
      `  font-family: 'SiteLiterata';`,
      `  font-style: italic;`,
      `  font-weight: 200 900;`,
      `  font-display: swap;`,
      `  src: url('${literataItalic}') format('truetype');`,
      `}`,
      `@font-face {`,
      `  font-family: 'SiteCormorant';`,
      `  font-style: normal;`,
      `  font-weight: 300 700;`,
      `  font-display: swap;`,
      `  src: url('${cormorant}') format('truetype');`,
      `}`,
      `@font-face {`,
      `  font-family: 'SiteNotoCJK';`,
      `  font-style: normal;`,
      `  font-weight: 400 700;`,
      `  font-display: swap;`,
      `  src: url('${notoCjk}') format('opentype');`,
      `}`
    ].join("\n");
    document.head.appendChild(style);
  }

  function esc(str) {
    return String(str == null ? "" : str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function norm(str) {
    if (!str) return "";
    return String(str)
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .replace(/đ/g, "d")
      .replace(/Đ/g, "d")
      .toLowerCase();
  }

  function capFirst(str) {
    if (str == null) return "";
    const s = String(str).normalize("NFC");
    if (!s) return "";
    const chars = Array.from(s);
    const first = chars[0];
    const upper = first === "đ" ? "Đ" : first.toLocaleUpperCase(_lang === "vi" ? "vi-VN" : "en-US");
    return upper + chars.slice(1).join("");
  }

  function fmtNum(n) {
    if (n == null || Number.isNaN(Number(n))) return "—";
    return Number(n).toLocaleString(_lang === "vi" ? "vi-VN" : "en-US");
  }

  function fmtPower(p) {
    if (p == null) return "—";
    const num = Number(p);
    if (Number.isNaN(num)) return "—";
    if (num >= 1000000) return (num / 1000000).toFixed(2).replace(/\.00$/, "") + "M";
    if (num >= 100000) return Math.round(num / 1000) + "K";
    if (num >= 10000) return (num / 1000).toFixed(1).replace(/\.0$/, "") + "K";
    return fmtNum(num);
  }

  function lang() {
    return _lang;
  }

  function theme() {
    return _theme;
  }

  function cb() {
    return _cb;
  }

  function t(en, vi) {
    if (_lang === "vi") {
      return (vi != null && vi !== "") ? String(vi) : String(en == null ? "" : en);
    }
    return (en != null && en !== "") ? String(en) : String(vi == null ? "" : vi);
  }

  function pick(obj, key) {
    if (obj == null) return "";
    if (typeof obj === "string" || typeof obj === "number") return String(obj);
    if (key == null) {
      if ("en" in obj || "vi" in obj) return t(obj.en, obj.vi);
      return "";
    }
    const val = obj[key];
    if (val && typeof val === "object" && ("en" in val || "vi" in val)) {
      return t(val.en, val.vi);
    }
    const enKey = key + "_en";
    const viKey = key + "_vi";
    if (viKey in obj || enKey in obj) {
      const enVal = enKey in obj ? obj[enKey] : val;
      const viVal = viKey in obj ? obj[viKey] : val;
      return t(enVal, viVal);
    }
    return val == null ? "" : String(val);
  }

  function mediaUrl(relFromAssets) {
    if (!relFromAssets) return "";
    const clean = String(relFromAssets).replace(/^\/+/, "").replace(/^assets\//, "");
    const cfg = global.SITE_CONFIG || {
      mediaBaseFromRoot: "../assets",
      mediaBaseFromPage: "../../assets"
    };
    const base = isRootPage() ? cfg.mediaBaseFromRoot : cfg.mediaBaseFromPage;
    const url = base.replace(/\/+$/, "") + "/" + clean;
    const ver = global.SITE_CONFIG && typeof global.SITE_CONFIG.mediaVersion === "string" ? global.SITE_CONFIG.mediaVersion : "";
    if (ver && url.indexOf("?") === -1) return url + "?v=" + encodeURIComponent(ver);
    return url;
  }

  function portraitThumbUrl(relFromAssets) {
    if (!relFromAssets) return "";
    const clean = String(relFromAssets).replace(/^\/+/, "").replace(/^assets\//, "");
    if (
      global.SITE_CONFIG &&
      global.SITE_CONFIG.hasPortraitThumbs === true &&
      /^portraits\/(cast|tribulation|beasts)\/.+\.webp$/i.test(clean)
    ) {
      return mediaUrl(clean.replace(/^portraits\//i, "portraits/thumbs/"));
    }
    return mediaUrl(relFromAssets);
  }

  function pageUrl(relFromSiteRoot) {
    const clean = String(relFromSiteRoot || "").replace(/^\.?\//, "");
    const prefix = isRootPage() ? "./" : "../";
    return prefix + clean;
  }

  function encodeHashObj(obj) {
    const parts = [];
    for (const [k, v] of Object.entries(obj || {})) {
      if (v === undefined || v === null || v === "") continue;
      parts.push(encodeURIComponent(k) + "=" + encodeURIComponent(String(v)));
    }
    return parts.length ? "#" + parts.join("&") : "";
  }

  function getHashParams() {
    const raw = (global.location.hash || "").replace(/^#/, "");
    const out = {};
    if (!raw) return out;
    for (const part of raw.split("&")) {
      if (!part) continue;
      const eq = part.indexOf("=");
      if (eq === -1) {
        out[decodeURIComponent(part)] = "";
      } else {
        const k = decodeURIComponent(part.slice(0, eq));
        const v = decodeURIComponent(part.slice(eq + 1));
        out[k] = v;
      }
    }
    return out;
  }

  function setHashParams(obj, opts) {
    const hash = encodeHashObj(obj);
    const base = global.location.href.split("#")[0];
    const target = base + hash;
    if (global.location.href === target) return;
    try {
      if (opts && opts.push) {
        global.history.pushState(null, "", target);
      } else {
        global.history.replaceState(null, "", target);
      }
    } catch (_) {
      global.location.hash = hash;
    }
  }

  function charUrl(id) {
    return pageUrl("characters/index.html" + (id ? "#id=" + encodeURIComponent(id) : ""));
  }

  function placeUrl(id) {
    return pageUrl("places/index.html" + (id != null && id !== "" ? "#id=" + encodeURIComponent(id) : ""));
  }

  function sectUrl(id) {
    return pageUrl("history/index.html" + (id ? "#sect=" + encodeURIComponent(id) : ""));
  }

  function historyUrl(params) {
    if (!params) return pageUrl("history/index.html");
    if (typeof params === "string") return pageUrl("history/index.html#event=" + encodeURIComponent(params));
    return pageUrl("history/index.html" + encodeHashObj(params));
  }

  function daoUrl(id) {
    return pageUrl("dao/index.html" + (id ? "#id=" + encodeURIComponent(id) : ""));
  }

  function codexUrl(tab, id) {
    const params = {};
    if (tab) params.tab = tab;
    if (id != null && id !== "") params.id = id;
    return pageUrl("codex/index.html" + encodeHashObj(params));
  }

  function daoDoUrl(nodeId) {
    return pageUrl("dao-do/index.html" + (nodeId != null && nodeId !== "" ? "#node=" + encodeURIComponent(nodeId) : ""));
  }

  function plannerUrl(preset) {
    if (!preset) return pageUrl("planner/index.html");
    if (typeof preset === "string") {
      return pageUrl("planner/index.html#cast=" + encodeURIComponent(preset));
    }
    return pageUrl("planner/index.html" + encodeHashObj(preset));
  }

  function elementName(id) {
    const m = ELEMENT_META[id];
    if (!m) return String(id || "");
    return _lang === "vi" ? m.vi : `${m.en} (${m.vi})`;
  }

  function elementColor(id) {
    if (id === "kim") {
      return _theme === "light" ? "#546070" : "#c4ccd4";
    }
    if (_cb === "red_green") {
      if (id === "moc") return _theme === "light" ? "#006c8a" : "#40b8d0";
      if (id === "hoa") return _theme === "light" ? "#b84a00" : "#f28c28";
      if (id === "huyet") return _theme === "light" ? "#8f2b68" : "#cc79a7";
    }
    const m = ELEMENT_META[id];
    return m ? m.color : "#c9a050";
  }

  function getRealmMeta(idOrIndex) {
    if (typeof idOrIndex === "number") return REALM_META[idOrIndex] || null;
    if (idOrIndex in REALM_BY_ID) return REALM_BY_ID[idOrIndex];
    const idx = Number(idOrIndex);
    return Number.isInteger(idx) ? (REALM_META[idx] || null) : null;
  }

  function realmName(idOrIndex) {
    const r = getRealmMeta(idOrIndex);
    if (!r) return String(idOrIndex == null ? "" : idOrIndex);
    return _lang === "vi" ? r.vi : r.en;
  }

  function realmStageName(idOrIndex, stageIdx) {
    const r = getRealmMeta(idOrIndex);
    if (!r || stageIdx == null) return "";
    const arr = _lang === "vi" ? r.stagesVi : r.stagesEn;
    return arr[stageIdx] || "";
  }

  function toast(msg) {
    let el = document.getElementById("siteToast");
    if (!el) {
      el = document.createElement("div");
      el.id = "siteToast";
      el.className = "site-toast";
      el.setAttribute("role", "status");
      el.setAttribute("aria-live", "polite");
      document.body.appendChild(el);
    }
    el.textContent = String(msg || "");
    el.classList.add("show");
    clearTimeout(_toastTimer);
    _toastTimer = setTimeout(() => el.classList.remove("show"), 1800);
  }

  function fallbackCopy(txt, cb) {
    const ta = document.createElement("textarea");
    ta.value = txt;
    ta.style.position = "fixed";
    ta.style.opacity = "0";
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand("copy"); } catch (_) {}
    document.body.removeChild(ta);
    cb();
  }

  function copyText(str, feedbackEl, doneLabel) {
    const txt = String(str == null ? "" : str);
    const label = doneLabel || t("Copied!", "Đã sao chép!");
    const finish = () => {
      if (feedbackEl && "textContent" in feedbackEl) {
        const orig = feedbackEl.textContent;
        feedbackEl.textContent = label;
        setTimeout(() => { feedbackEl.textContent = orig; }, 1400);
      } else {
        toast(label);
      }
    };
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(txt).then(finish).catch(() => fallbackCopy(txt, finish));
    } else {
      fallbackCopy(txt, finish);
    }
  }

  function applyThemeDom(mode) {
    _theme = mode === "light" ? "light" : "dark";
    if (_theme === "light") {
      document.documentElement.setAttribute("data-theme", "light");
    } else {
      document.documentElement.removeAttribute("data-theme");
    }
    const btn = document.getElementById("siteThemeBtn");
    if (btn) {
      btn.textContent = _theme === "light" ? "☾" : "☀";
      btn.title = _theme === "light"
        ? t("Switch to Dark Hardwood", "Chuyển sang Nền Gỗ Tối")
        : t("Switch to Light Parchment", "Chuyển sang Giấy Cổ Sáng");
      btn.setAttribute("aria-label", btn.title);
    }
  }

  function setTheme(mode) {
    applyThemeDom(mode);
    writeStorage(STORAGE_THEME, _theme);
    global.dispatchEvent(new CustomEvent("site:themechange", { detail: { theme: _theme } }));
  }

  function applyCbDom(mode) {
    _cb = mode === "red_green" ? "red_green" : "none";
    if (_cb === "red_green") {
      document.documentElement.setAttribute("data-cb", "red_green");
    } else {
      document.documentElement.removeAttribute("data-cb");
    }
    const btn = document.getElementById("siteCbBtn");
    if (btn) {
      const on = _cb === "red_green";
      btn.classList.toggle("active", on);
      btn.setAttribute("aria-pressed", on ? "true" : "false");
      const label = on
        ? t("Colourblind Mode: Red-Green ON (click to disable)", "Chế độ Mù Màu: Đỏ-Xanh BẬT (nhấn để tắt)")
        : t("Colourblind Mode: Off (click for Red-Green palette)", "Chế độ Mù Màu: Tắt (nhấn bật bảng màu Đỏ-Xanh)");
      btn.title = label;
      btn.setAttribute("aria-label", label);
    }
  }

  function setCb(mode) {
    applyCbDom(mode);
    writeStorage(STORAGE_CB, _cb);
    global.dispatchEvent(new CustomEvent("site:cbchange", { detail: { cb: _cb } }));
  }

  function syncDocumentTitle() {
    if (typeof document === "undefined") return;
    const siteSuffix = t("Cultivation Compendium", "Tu Tiên Bách Khoa");
    if (_opts.pageId === "home") {
      document.title = siteSuffix;
      return;
    }
    const pageTitle = t(_opts.titleEn, _opts.titleVi);
    document.title = pageTitle ? `${pageTitle} · ${siteSuffix}` : siteSuffix;
  }

  function updateDomI18n() {
    document.documentElement.lang = _lang;
    const siteTitle = t("Cultivation Compendium", "Tu Tiên Chí");
    syncDocumentTitle();

    const brandLabel = document.getElementById("siteBrandLabel");
    if (brandLabel) brandLabel.textContent = siteTitle;

    for (const el of document.querySelectorAll("[data-nav-id]")) {
      const sec = NAV_SECTIONS.find(s => s.id === el.dataset.navId);
      if (!sec) continue;
      const lbl = el.querySelector(".site-nav-txt");
      if (lbl) lbl.textContent = t(sec.en, sec.vi);
      else el.textContent = t(sec.en, sec.vi);
      if (el.classList.contains("is-coming")) {
        el.title = t("Coming Soon · Wave 4", "Sắp ra mắt · Giai đoạn 4");
      }
    }

    const searchLbl = document.getElementById("siteSearchLabel");
    if (searchLbl) searchLbl.textContent = t("Quick Search", "Tìm Nhanh");

    const searchInput = document.getElementById("siteSearchInput");
    if (searchInput) {
      searchInput.placeholder = t(
        "Search characters, sects, places, Đạo ways, techniques, items, traits...",
        "Tìm nhân vật, tông môn, địa danh, đạo lộ, công pháp, pháp bảo, đặc tính..."
      );
    }

    const searchFoot = document.getElementById("siteSearchFooterHint");
    if (searchFoot) {
      searchFoot.textContent = t(
        "↑↓ Navigate · Enter Open · Esc Close",
        "↑↓ Di chuyển · Enter Mở · Esc Đóng"
      );
    }

    const btnEn = document.getElementById("siteLangEn");
    const btnVi = document.getElementById("siteLangVi");
    if (btnEn) btnEn.classList.toggle("active", _lang === "en");
    if (btnVi) btnVi.classList.toggle("active", _lang === "vi");

    const helpBtn = document.getElementById("siteHelpBtn");
    if (helpBtn) {
      const hTitle = t("Keyboard Shortcuts (?)", "Phím Tắt (?)");
      helpBtn.title = hTitle;
      helpBtn.setAttribute("aria-label", hTitle);
    }

    const scrollBtn = document.getElementById("siteScrollTop");
    if (scrollBtn) {
      const sTitle = t("Back to top", "Về đầu trang");
      scrollBtn.title = sTitle;
      scrollBtn.setAttribute("aria-label", sTitle);
    }

    renderShortcutsModal();

    // Declarative bilingual elements anywhere on the page
    for (const el of document.querySelectorAll("[data-i18n-en]")) {
      el.textContent = t(el.dataset.i18nEn, el.dataset.i18nVi);
    }
    for (const el of document.querySelectorAll("[data-i18n-ph-en]")) {
      el.setAttribute("placeholder", t(el.dataset.i18nPhEn, el.dataset.i18nPhVi));
    }

    applyThemeDom(_theme);
    applyCbDom(_cb);
  }

  function setLang(nextLang) {
    const cleaned = nextLang === "vi" ? "vi" : "en";
    if (cleaned === _lang && _initialized) return;
    _lang = cleaned;
    writeStorage(STORAGE_LANG, _lang);
    updateDomI18n();
    renderSearchResults();
    global.dispatchEvent(new CustomEvent("site:langchange", { detail: { lang: _lang } }));
  }

  function onLangChange(fn) {
    const handler = (ev) => fn(ev.detail.lang);
    global.addEventListener("site:langchange", handler);
    return () => global.removeEventListener("site:langchange", handler);
  }

  function onThemeChange(fn) {
    const handler = (ev) => fn(ev.detail.theme);
    global.addEventListener("site:themechange", handler);
    return () => global.removeEventListener("site:themechange", handler);
  }

  function onCbChange(fn) {
    const handler = (ev) => fn(ev.detail.cb);
    global.addEventListener("site:cbchange", handler);
    return () => global.removeEventListener("site:cbchange", handler);
  }

  /* ---- Global Search Index & Modal ---- */

  function kindLabel(k) {
    const kl = SEARCH_KIND_LABELS[k];
    return kl ? t(kl.en, kl.vi) : String(k || "");
  }

  function searchCategoryForKind(k) {
    return KIND_TO_CATEGORY[k] || "codex";
  }

  function renderSearchMetaPills(m) {
    const parts = [];
    if (m.rl != null && m.rl >= 0 && m.rl <= 4) {
      parts.push(`<span class="badge realm-${m.rl}">${esc(realmName(m.rl))}</span>`);
    }
    if (m.el && ELEMENT_META[m.el]) {
      const em = ELEMENT_META[m.el];
      const lbl = _lang === "vi" ? em.vi : em.en;
      parts.push(`<span class="el-pill el-${esc(m.el)}">${esc(em.han)} ${esc(lbl)}</span>`);
    }
    const cat = searchCategoryForKind(m.k);
    parts.push(`<span class="site-search-kind kind-cat-${esc(cat)}">${esc(kindLabel(m.k))}</span>`);
    return `<div class="site-search-meta-pills">${parts.join("")}</div>`;
  }

  function getSearchItems() {
    if (_cachedSearchList) return _cachedSearchList;
    const raw = [];
    if (global.SITE_META && Array.isArray(global.SITE_META.searchIndex)) {
      for (const item of global.SITE_META.searchIndex) raw.push(item);
    }
    for (const item of _extraSearchItems) raw.push(item);

    const deduped = [];
    const seenUrls = new Set();
    for (const it of raw) {
      const u = it.u || it.url || "";
      const k = it.k || it.kind || "item";
      const id = it.id || "";
      const key = u ? `${u}::${k}` : `${k}:${id}`;
      // Also collapse exact same URL registered by a subpage under a different kind (e.g. dao vs keystone)
      if (u && seenUrls.has(u) && k !== "history") continue;
      if (seenUrls.has(key)) continue;
      if (u && k !== "history") seenUrls.add(u);
      seenUrls.add(key);

      const en = it.n || it.en || it.name || "";
      const vi = it.nv || it.vi || it.name_vi || en;
      const han = it.h || it.han || "";
      const subEn = it.s || it.subEn || "";
      const subVi = it.sv || it.subVi || subEn;
      const el = it.el || "";
      const rl = (it.rl != null && it.rl !== "") ? Number(it.rl) : null;
      const em = el && ELEMENT_META[el] ? `${ELEMENT_META[el].en} ${ELEMENT_META[el].vi} ${ELEMENT_META[el].han}` : "";
      const rm = (rl != null && REALM_META[rl]) ? `${REALM_META[rl].en} ${REALM_META[rl].vi}` : "";
      const kl = SEARCH_KIND_LABELS[k];
      const klTxt = kl ? `${kl.en} ${kl.vi}` : k;
      deduped.push({
        k,
        cat: searchCategoryForKind(k),
        id,
        en,
        vi,
        han,
        subEn,
        subVi,
        u,
        el,
        rl,
        hay: norm([en, vi, han, id, subEn, subVi, em, rm, klTxt].join(" "))
      });
    }
    _cachedSearchList = deduped;
    return _cachedSearchList;
  }

  function registerSearchItems(items) {
    if (!Array.isArray(items) || !items.length) return;
    _extraSearchItems = _extraSearchItems.concat(items);
    _cachedSearchList = null;
  }

  function resolveSearchUrl(u) {
    if (!u) return pageUrl("index.html");
    if (/^(https?:|mailto:|#|\.\.?\/)/.test(u)) return u;
    return pageUrl(u);
  }

  function renderSearchCatChips() {
    const bar = document.getElementById("siteSearchCats");
    if (!bar) return;
    const list = getSearchItems();
    const counts = { all: list.length };
    for (const it of list) {
      counts[it.cat] = (counts[it.cat] || 0) + 1;
    }
    bar.innerHTML = SEARCH_CATEGORIES.map(c => {
      const act = c.id === _searchCat ? " active" : "";
      const cnt = counts[c.id] || 0;
      return `<button type="button" class="site-search-cat${act}" data-scat="${esc(c.id)}">
        <span>${esc(t(c.en, c.vi))}</span>
        <span class="site-search-cat-cnt">${fmtNum(cnt)}</span>
      </button>`;
    }).join("");
  }

  function renderSearchResults() {
    const host = document.getElementById("siteSearchResults");
    const input = document.getElementById("siteSearchInput");
    const countEl = document.getElementById("siteSearchCount");
    if (!host || !input) return;

    renderSearchCatChips();
    const fullList = getSearchItems();
    if (!fullList.length) {
      host.innerHTML = `<div class="site-search-empty">${esc(t(
        "Global search index not loaded on this page. Visit Home or include site_meta.js.",
        "Chỉ mục tìm kiếm toàn cục chưa được nạp trên trang này."
      ))}</div>`;
      if (countEl) countEl.textContent = "";
      _searchMatches = [];
      return;
    }

    const list = _searchCat === "all" ? fullList : fullList.filter(it => it.cat === _searchCat);
    const q = norm(input.value.trim());
    const tokens = q ? q.split(/\s+/).filter(Boolean) : [];

    let matches;
    let totalMatched = 0;
    if (!tokens.length) {
      totalMatched = list.length;
      matches = list.slice(0, 18);
    } else {
      const scored = [];
      for (const it of list) {
        let ok = true;
        for (const tok of tokens) {
          if (it.hay.indexOf(tok) === -1) { ok = false; break; }
        }
        if (!ok) continue;
        const primary = norm(_lang === "vi" ? it.vi : it.en);
        const secondary = norm(_lang === "vi" ? it.en : it.vi);
        let score = 0;
        if (primary === q || secondary === q) score += 120;
        else if (primary.startsWith(q) || secondary.startsWith(q)) score += 70;
        else if (primary.indexOf(q) !== -1 || secondary.indexOf(q) !== -1) score += 35;
        if (it.k === "character" || it.k === "dao" || it.k === "sect" || it.k === "project" || it.k === "keystone") score += 6;
        if (it.rl === 4) score += 3;
        scored.push({ it, score });
      }
      totalMatched = scored.length;
      scored.sort((a, b) => b.score - a.score || a.it.en.localeCompare(b.it.en));
      matches = scored.slice(0, 32).map(x => x.it);
    }

    _searchMatches = matches;
    if (_searchActiveIdx >= matches.length) _searchActiveIdx = 0;

    if (countEl) {
      countEl.textContent = tokens.length
        ? `${fmtNum(totalMatched)} ${t("matches", "kết quả")}${totalMatched > matches.length ? ` (${t("top", "hiện")} ${matches.length})` : ""}`
        : `${fmtNum(list.length)} ${t("indexed entries", "mục đã lập chỉ mục")}`;
    }

    if (!matches.length) {
      host.innerHTML = `<div class="site-search-empty">${esc(t(
        "No matching entries found. Try another keyword or switch category filter.",
        "Không tìm thấy mục nào phù hợp. Hãy thử từ khóa khác hoặc đổi bộ lọc nhóm."
      ))}</div>`;
      return;
    }

    host.innerHTML = matches.map((m, idx) => {
      const title = t(m.en, m.vi);
      const sub = t(m.subEn, m.subVi);
      const href = resolveSearchUrl(m.u);
      return `<a class="site-search-item${idx === _searchActiveIdx ? " active" : ""}" data-sidx="${idx}" href="${esc(href)}">
        <div class="site-search-item-main">
          <div class="site-search-item-title">
            <span>${esc(title)}</span>
            ${m.han ? `<span class="site-search-item-han">${esc(m.han)}</span>` : ""}
          </div>
          ${sub ? `<div class="site-search-item-sub">${esc(sub)}</div>` : ""}
        </div>
        ${renderSearchMetaPills(m)}
      </a>`;
    }).join("");
  }

  function openSearch(initialQuery) {
    closeShortcuts();
    const modal = document.getElementById("siteSearchModal");
    const input = document.getElementById("siteSearchInput");
    if (!modal || !input) return;
    modal.classList.add("open");
    if (typeof initialQuery === "string") input.value = initialQuery;
    _searchActiveIdx = 0;
    renderSearchResults();
    setTimeout(() => { input.focus(); input.select(); }, 10);
  }

  function closeSearch() {
    const modal = document.getElementById("siteSearchModal");
    if (modal) modal.classList.remove("open");
  }

  /* ---- Global Keyboard Shortcuts Modal (?) ---- */

  const SHORTCUT_GROUPS = [
    {
      wide: true,
      en: "Global",
      vi: "Toàn Cục",
      items: [
        { keys: ["Ctrl+K", "/"], en: "Search Compendium", vi: "Tìm kiếm Bách Khoa" },
        { keys: ["L"], en: "Toggle EN / VI", vi: "Đổi ngôn ngữ EN / VI" },
        { keys: ["T"], en: "Toggle Dark / Light", vi: "Đổi giao diện Tối / Sáng" },
        { keys: ["?"], en: "Keyboard Shortcuts", vi: "Bảng Phím Tắt" },
        { keys: ["Esc"], en: "Close Modal / Drawer", vi: "Đóng hộp thoại / ngăn kéo" }
      ]
    },
    {
      wide: false,
      en: "World History Map",
      vi: "Bản Đồ Thế Giới Sử",
      items: [
        { keys: ["Space"], en: "Play / Pause Chronicle", vi: "Chạy / Tạm dừng biên niên sử" },
        { keys: ["←", "→"], en: "Step Prev / Next Event", vi: "Lùi / Tiến sự kiện" }
      ]
    },
    {
      wide: false,
      en: "Places & Projects",
      vi: "Địa Danh & Công Trình",
      items: [
        { keys: ["←", "→"], en: "Step Great Project Stage", vi: "Đổi giai đoạn Đại Công Trình" }
      ]
    },
    {
      wide: true,
      en: "Đạo Đồ Tree",
      vi: "Tinh Bàn Đạo Đồ",
      items: [
        { keys: ["Ctrl+Z"], en: "Undo Node", vi: "Hoàn tác điểm nút" },
        { keys: ["Scroll"], en: "Zoom to Cursor", vi: "Phóng to tại con trỏ" },
        { keys: ["Drag"], en: "Pan", vi: "Kéo di chuyển" }
      ]
    }
  ];

  function renderShortcutsModal() {
    const host = document.getElementById("siteShortcutsDialog");
    if (!host) return;
    const groupsHtml = SHORTCUT_GROUPS.map(g => {
      const rowsHtml = g.items.map(it => {
        const keysHtml = it.keys
          .map(k => `<kbd class="sc-kbd">${esc(k)}</kbd>`)
          .join(`<span class="sc-sep">/</span>`);
        return `<div class="sc-row">
          <span class="sc-desc">${esc(t(it.en, it.vi))}</span>
          <span class="sc-keys">${keysHtml}</span>
        </div>`;
      }).join("");
      return `<section class="sc-group${g.wide ? " sc-group-wide" : ""}">
        <h3 class="sc-group-title">${esc(t(g.en, g.vi))}</h3>
        <div class="sc-list">${rowsHtml}</div>
      </section>`;
    }).join("");

    host.innerHTML = `
      <div class="sc-header">
        <div class="sc-title-wrap">
          <span class="sc-seal" aria-hidden="true">鍵</span>
          <div>
            <h2 class="sc-title">${esc(t("Keyboard Shortcuts", "Bảng Phím Tắt"))}</h2>
            <div class="sc-sub">${esc(t("Quick navigation across every Compendium archive", "Thao tác nhanh trên toàn bộ các chuyên mục Bách Khoa"))}</div>
          </div>
        </div>
        <button type="button" class="btn btn-xs" id="siteShortcutsCloseBtn" aria-label="Close">Esc</button>
      </div>
      <div class="sc-body">${groupsHtml}</div>
      <div class="sc-footer">
        <span>${esc(t("Shortcuts pause automatically while typing in inputs.", "Phím tắt tự động tạm dừng khi đang gõ trong ô nhập liệu."))}</span>
        <span>${esc(t("Press ? or Esc to close", "Nhấn ? hoặc Esc để đóng"))}</span>
      </div>
    `;
    const closeBtn = document.getElementById("siteShortcutsCloseBtn");
    if (closeBtn) closeBtn.addEventListener("click", closeShortcuts);
  }

  function openShortcuts() {
    closeSearch();
    const modal = document.getElementById("siteShortcutsModal");
    if (!modal) return;
    renderShortcutsModal();
    modal.classList.add("open");
    const closeBtn = document.getElementById("siteShortcutsCloseBtn");
    if (closeBtn) setTimeout(() => closeBtn.focus(), 10);
  }

  function closeShortcuts() {
    const modal = document.getElementById("siteShortcutsModal");
    if (modal) modal.classList.remove("open");
  }

  function isEditableTarget(el) {
    if (!el || el.nodeType !== 1) return false;
    const tag = el.tagName ? el.tagName.toUpperCase() : "";
    if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return true;
    if (el.isContentEditable) return true;
    if (el.closest && el.closest("[contenteditable=''], [contenteditable='true']")) return true;
    return false;
  }

  /* ---- Automatic Image Fade-In Enhancement ---- */

  function enhanceOneImg(img) {
    if (!img || img.nodeType !== 1 || img.tagName !== "IMG") return;
    if (img.dataset.imgEnh === "1" || img.dataset.noFade === "1") return;
    img.dataset.imgEnh = "1";

    // Cached / already-decoded image: skip animation immediately to avoid flicker
    if (img.complete && img.naturalWidth > 0) {
      img.classList.remove("img-loading");
      img.classList.add("img-loaded");
      return;
    }

    img.classList.add("img-loading");
    let shimmerHost = null;
    const parent = img.parentElement;
    if (parent && parent.tagName !== "BODY" && !parent.classList.contains("img-shimmer")) {
      const isMediaFrame = (parent.matches && parent.matches(SHIMMER_HOST_SELECTOR)) ||
        (parent.childElementCount === 1 && (parent.tagName === "DIV" || parent.tagName === "SPAN" || parent.tagName === "FIGURE"));
      if (isMediaFrame) {
        parent.classList.add("img-shimmer");
        shimmerHost = parent;
      }
    }

    const reveal = () => {
      img.classList.remove("img-loading");
      img.classList.add("img-loaded");
      if (shimmerHost && !shimmerHost.querySelector("img.img-loading")) {
        shimmerHost.classList.remove("img-shimmer");
      }
    };
    img.addEventListener("load", reveal, { once: true });
    img.addEventListener("error", reveal, { once: true });

    // Guard against images finishing load between check and listener registration
    if (img.complete && img.naturalWidth > 0) {
      reveal();
    }
  }

  function enhanceImages(root) {
    const scope = root || document;
    if (scope && scope.nodeType === 1 && scope.tagName === "IMG") {
      enhanceOneImg(scope);
      return;
    }
    if (!scope || !scope.querySelectorAll) return;
    const imgs = scope.querySelectorAll("img:not([data-img-enh='1'])");
    for (let i = 0; i < imgs.length; i++) {
      enhanceOneImg(imgs[i]);
    }
  }

  function startImageObserver() {
    if (_imgObserver || typeof MutationObserver === "undefined" || !document.body) return;
    _imgObserver = new MutationObserver((mutations) => {
      for (let i = 0; i < mutations.length; i++) {
        const added = mutations[i].addedNodes;
        for (let j = 0; j < added.length; j++) {
          const node = added[j];
          if (node.nodeType !== 1) continue;
          if (node.tagName === "IMG") {
            enhanceOneImg(node);
          } else if (node.querySelectorAll) {
            const imgs = node.querySelectorAll("img:not([data-img-enh='1'])");
            for (let k = 0; k < imgs.length; k++) enhanceOneImg(imgs[k]);
          }
        }
      }
    });
    _imgObserver.observe(document.body, { childList: true, subtree: true });
  }

  /* ---- Floating Scroll-to-Top Brass Button ---- */

  function mountScrollToTop() {
    if (_opts.pageId === "dao-do" || document.getElementById("siteScrollTop")) return;
    const btn = document.createElement("button");
    btn.type = "button";
    btn.id = "siteScrollTop";
    btn.className = "site-scroll-top";
    btn.innerHTML = "&#8593;";
    const label = t("Back to top", "Về đầu trang");
    btn.title = label;
    btn.setAttribute("aria-label", label);
    document.body.appendChild(btn);

    const syncVisibility = () => {
      const y = global.scrollY != null ? global.scrollY : (document.documentElement.scrollTop || 0);
      btn.classList.toggle("visible", y > 480);
    };
    global.addEventListener("scroll", syncVisibility, { passive: true });
    syncVisibility();

    btn.addEventListener("click", () => {
      const reduced = global.matchMedia && global.matchMedia("(prefers-reduced-motion: reduce)").matches;
      global.scrollTo({ top: 0, behavior: reduced ? "auto" : "smooth" });
    });
  }

  function openDrawer() {
    const d = document.getElementById("siteDrawer");
    const b = document.getElementById("siteDrawerBackdrop");
    if (d) d.classList.add("open");
    if (b) b.classList.add("open");
  }

  function closeDrawer() {
    const d = document.getElementById("siteDrawer");
    const b = document.getElementById("siteDrawerBackdrop");
    if (d) d.classList.remove("open");
    if (b) b.classList.remove("open");
  }

  function mountShellChrome() {
    if (document.getElementById("siteNavHeader")) return;

    const sectionsMeta = (global.SITE_META && global.SITE_META.sections) || {};
    const navLinksHtml = NAV_SECTIONS.map(sec => {
      const active = sec.id === _opts.pageId ? " active" : "";
      const secMeta = sectionsMeta[sec.id];
      const isComing = sec.id !== "home" && secMeta && (secMeta.status === "coming" || secMeta.ready === false);
      const cls = `site-nav-link${active}${isComing ? " is-coming" : ""}`;
      const titleAttr = isComing ? ` title="${esc(t("Coming Soon · Wave 4", "Sắp ra mắt · Giai đoạn 4"))}"` : "";
      const dot = isComing ? `<span class="site-nav-soon" aria-hidden="true"></span>` : "";
      return `<a class="${cls}" data-nav-id="${sec.id}" href="${esc(pageUrl(sec.path))}"${titleAttr}><span class="site-nav-txt">${esc(t(sec.en, sec.vi))}</span>${dot}</a>`;
    }).join("");

    const navEl = document.createElement("header");
    navEl.id = "siteNavHeader";
    navEl.className = "site-nav";
    navEl.innerHTML = `
      <div class="site-nav-inner">
        <a class="site-brand" href="${esc(pageUrl("index.html"))}">
          <span class="site-brand-seal" aria-hidden="true">道</span>
          <span id="siteBrandLabel">${esc(t("Cultivation Compendium", "Tu Tiên Chí"))}</span>
        </a>
        <nav class="site-nav-links" aria-label="Primary navigation">${navLinksHtml}</nav>
        <div class="site-nav-controls">
          <button type="button" class="site-search-trigger" id="siteSearchTrigger" title="Ctrl+K">
            <span aria-hidden="true">&#128269;</span>
            <span class="site-search-label" id="siteSearchLabel">${esc(t("Quick Search", "Tìm Nhanh"))}</span>
            <kbd class="site-kbd">Ctrl+K</kbd>
          </button>
          <div class="site-lang-toggle" role="group" aria-label="Language">
            <button type="button" id="siteLangEn" class="${_lang === "en" ? "active" : ""}">EN</button>
            <button type="button" id="siteLangVi" class="${_lang === "vi" ? "active" : ""}">VI</button>
          </div>
          <button type="button" class="site-theme-btn" id="siteThemeBtn" aria-label="Toggle theme"></button>
          <button type="button" class="site-cb-btn" id="siteCbBtn" aria-label="Toggle colourblind palette" aria-pressed="false">CB</button>
          <button type="button" class="site-help-btn" id="siteHelpBtn" aria-label="Keyboard Shortcuts (?)" title="Keyboard Shortcuts (?)">?</button>
          <button type="button" class="site-menu-btn" id="siteMenuBtn" aria-label="Open menu">&#9776;</button>
        </div>
      </div>
    `;

    const drawerBackdrop = document.createElement("div");
    drawerBackdrop.id = "siteDrawerBackdrop";
    drawerBackdrop.className = "site-drawer-backdrop";

    const drawer = document.createElement("aside");
    drawer.id = "siteDrawer";
    drawer.className = "site-drawer";
    drawer.setAttribute("aria-label", "Mobile navigation");
    drawer.innerHTML = `
      <div class="site-drawer-head">
        <span class="site-brand"><span class="site-brand-seal">道</span><span>${esc(t("Compendium", "Tu Tiên Chí"))}</span></span>
        <button type="button" class="btn btn-xs" id="siteDrawerClose">&times;</button>
      </div>
      <nav class="site-drawer-nav">${navLinksHtml}</nav>
    `;

    const searchModal = document.createElement("div");
    searchModal.id = "siteSearchModal";
    searchModal.className = "site-search-modal";
    searchModal.setAttribute("role", "dialog");
    searchModal.setAttribute("aria-modal", "true");
    searchModal.setAttribute("aria-label", "Global search");
    searchModal.innerHTML = `
      <div class="site-search-dialog">
        <div class="site-search-input-wrap">
          <span class="site-search-icon" aria-hidden="true">&#128269;</span>
          <input id="siteSearchInput" class="site-search-input" type="text" autocomplete="off" spellcheck="false">
          <button type="button" class="btn btn-xs" id="siteSearchCloseBtn">Esc</button>
        </div>
        <div id="siteSearchCats" class="site-search-cats" role="tablist" aria-label="Search category"></div>
        <div id="siteSearchResults" class="site-search-results"></div>
        <div class="site-search-footer">
          <span id="siteSearchFooterHint"></span>
          <span id="siteSearchCount"></span>
        </div>
      </div>
    `;

    const shortcutsModal = document.createElement("div");
    shortcutsModal.id = "siteShortcutsModal";
    shortcutsModal.className = "modal-backdrop site-shortcuts-modal";
    shortcutsModal.setAttribute("role", "dialog");
    shortcutsModal.setAttribute("aria-modal", "true");
    shortcutsModal.setAttribute("aria-label", "Keyboard Shortcuts");
    shortcutsModal.innerHTML = `<div class="site-shortcuts-dialog" id="siteShortcutsDialog"></div>`;

    document.body.insertBefore(navEl, document.body.firstChild);
    document.body.appendChild(drawerBackdrop);
    document.body.appendChild(drawer);
    document.body.appendChild(searchModal);
    document.body.appendChild(shortcutsModal);
    renderShortcutsModal();
    mountScrollToTop();

    // Wire events
    document.getElementById("siteLangEn").addEventListener("click", () => setLang("en"));
    document.getElementById("siteLangVi").addEventListener("click", () => setLang("vi"));
    document.getElementById("siteThemeBtn").addEventListener("click", () => setTheme(_theme === "light" ? "dark" : "light"));
    document.getElementById("siteCbBtn").addEventListener("click", () => {
      const nextCb = _cb === "red_green" ? "none" : "red_green";
      setCb(nextCb);
      toast(
        nextCb === "red_green"
          ? t("Colourblind palette: Red-Green ON", "Bảng màu Mù Màu: Đỏ-Xanh BẬT")
          : t("Colourblind palette: Off", "Bảng màu Mù Màu: Tắt")
      );
    });
    document.getElementById("siteHelpBtn").addEventListener("click", () => {
      if (shortcutsModal.classList.contains("open")) closeShortcuts(); else openShortcuts();
    });
    document.getElementById("siteSearchTrigger").addEventListener("click", () => openSearch());
    document.getElementById("siteMenuBtn").addEventListener("click", openDrawer);
    document.getElementById("siteDrawerClose").addEventListener("click", closeDrawer);
    drawerBackdrop.addEventListener("click", closeDrawer);
    shortcutsModal.addEventListener("click", (e) => { if (e.target === shortcutsModal) closeShortcuts(); });

    const searchInput = document.getElementById("siteSearchInput");
    const searchCats = document.getElementById("siteSearchCats");
    const searchResults = document.getElementById("siteSearchResults");
    document.getElementById("siteSearchCloseBtn").addEventListener("click", closeSearch);
    searchModal.addEventListener("click", (e) => { if (e.target === searchModal) closeSearch(); });
    searchCats.addEventListener("click", (e) => {
      const btn = e.target.closest("[data-scat]");
      if (!btn) return;
      _searchCat = btn.dataset.scat || "all";
      _searchActiveIdx = 0;
      renderSearchResults();
      searchInput.focus();
    });
    searchResults.addEventListener("click", (e) => {
      const a = e.target.closest("a.site-search-item");
      if (a) closeSearch();
    });
    searchInput.addEventListener("input", () => {
      _searchActiveIdx = 0;
      renderSearchResults();
    });
    searchInput.addEventListener("keydown", (e) => {
      if (e.key === "ArrowDown") {
        e.preventDefault();
        if (_searchMatches.length) {
          _searchActiveIdx = (_searchActiveIdx + 1) % _searchMatches.length;
          updateSearchHighlight();
        }
      } else if (e.key === "ArrowUp") {
        e.preventDefault();
        if (_searchMatches.length) {
          _searchActiveIdx = (_searchActiveIdx - 1 + _searchMatches.length) % _searchMatches.length;
          updateSearchHighlight();
        }
      } else if (e.key === "Enter") {
        if (_searchMatches[_searchActiveIdx]) {
          e.preventDefault();
          const target = resolveSearchUrl(_searchMatches[_searchActiveIdx].u);
          closeSearch();
          global.location.href = target;
        }
      }
    });

    document.addEventListener("keydown", (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        const isOpen = searchModal.classList.contains("open");
        if (isOpen) closeSearch(); else openSearch();
        return;
      }
      if (e.key === "Escape") {
        if (searchModal.classList.contains("open")) closeSearch();
        if (shortcutsModal.classList.contains("open")) closeShortcuts();
        closeDrawer();
        return;
      }

      // Safe single-key global shortcuts (never inside editable inputs or with Ctrl/Alt/Meta)
      if (e.ctrlKey || e.altKey || e.metaKey) return;
      if (isEditableTarget(e.target)) return;

      const searchOpen = searchModal.classList.contains("open");
      const shortcutsOpen = shortcutsModal.classList.contains("open");

      if (e.key === "?") {
        e.preventDefault();
        if (shortcutsOpen) closeShortcuts(); else openShortcuts();
        return;
      }
      if (e.key === "/" && !e.shiftKey && !searchOpen && !shortcutsOpen) {
        e.preventDefault();
        openSearch();
        return;
      }
      if (searchOpen) return;

      const lk = e.key.toLowerCase();
      if (lk === "l") {
        e.preventDefault();
        const nextLang = _lang === "vi" ? "en" : "vi";
        setLang(nextLang);
        toast(nextLang === "vi" ? "Ngôn ngữ: Tiếng Việt (VI)" : "Language: English (EN)");
      } else if (lk === "t") {
        e.preventDefault();
        const nextTheme = _theme === "light" ? "dark" : "light";
        setTheme(nextTheme);
        toast(
          nextTheme === "light"
            ? t("Theme: Light Parchment", "Giao diện: Giấy Cổ Sáng")
            : t("Theme: Dark Hardwood", "Giao diện: Nền Gỗ Tối")
        );
      }
    });
  }

  function updateSearchHighlight() {
    const items = document.querySelectorAll("#siteSearchResults .site-search-item");
    items.forEach((el, idx) => {
      const isAct = idx === _searchActiveIdx;
      el.classList.toggle("active", isAct);
      if (isAct && el.scrollIntoView) el.scrollIntoView({ block: "nearest" });
    });
  }

  function init(options) {
    _opts = Object.assign({}, _opts, options || {});
    injectFavicon();
    injectBundleFonts();
    if (options && Array.isArray(options.searchIndex)) {
      registerSearchItems(options.searchIndex);
    }
    const savedLang = readStorage(STORAGE_LANG, "en");
    _lang = savedLang === "vi" ? "vi" : "en";
    const savedTheme = readStorage(STORAGE_THEME, null) || readStorage(LEGACY_THEME, "dark");
    _theme = savedTheme === "light" ? "light" : "dark";
    const savedCb = readStorage(STORAGE_CB, "none");
    _cb = savedCb === "red_green" ? "red_green" : "none";

    applyThemeDom(_theme);
    applyCbDom(_cb);
    mountShellChrome();
    updateDomI18n();
    enhanceImages(document);
    startImageObserver();
    _initialized = true;
    return global.SiteShell;
  }

  // Register bespoke favicon & bundled Vietnamese-complete fonts immediately before first paint
  injectFavicon();
  injectBundleFonts();

  global.SiteShell = {
    init,
    lang,
    setLang,
    onLangChange,
    theme,
    setTheme,
    onThemeChange,
    cb,
    setCb,
    onCbChange,
    t,
    pick,
    mediaUrl,
    portraitThumbUrl,
    pageUrl,
    esc,
    norm,
    capFirst,
    fmtNum,
    fmtPower,
    copyText,
    toast,
    getHashParams,
    setHashParams,
    charUrl,
    placeUrl,
    sectUrl,
    historyUrl,
    daoUrl,
    codexUrl,
    daoDoUrl,
    plannerUrl,
    openSearch,
    closeSearch,
    openShortcuts,
    closeShortcuts,
    enhanceImages,
    registerSearchItems,
    kindLabel,
    searchCategoryForKind,
    renderSearchMetaPills,
    SEARCH_CATEGORIES,
    SEARCH_KIND_LABELS,
    elementName,
    elementColor,
    realmName,
    realmStageName,
    NAV_SECTIONS,
    ELEMENT_META,
    REALM_META,
    REALM_BY_ID
  };
})(window);
