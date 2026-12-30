export {
  isPoEntryMissing,
  parsePo,
  poEntryKey,
  validateCatalogAgainstBase,
  type PoCatalog,
  type PoCoverageDiff,
  type PoEntry,
  type PoPluralForms,
} from "./po_parser.js";

export {
  DEFAULT_CATALOG_BASE_URL,
  DEFAULT_FALLBACK_LOCALE,
  L10nStore,
  PSEUDO_LOCALE,
  pseudoTransform,
  substituteTokens,
  type L10nConfig,
  type LocaleListener,
  type LocaleLoader,
  type LocaleProfile,
  type TranslationParams,
} from "./l10n.js";

export {
  extractMarkupLinks,
  flattenMarkup,
  parseMarkup,
  stripMarkup,
  type MarkupItalicNode,
  type MarkupLinkNode,
  type MarkupNode,
  type MarkupSymbolNode,
  type MarkupTextNode,
} from "./markup.js";

export {
  DEFAULT_SLOT_MAX_BYTES,
  DEFAULT_SLOT_STEM,
  MIN_SLOT_MAX_BYTES,
  RESERVED_SLOT_PREFIX,
  fnv1a32,
  fold,
  isWindowsReserved,
  nfc,
  safeSlotStem,
  toNfc,
} from "./text_norm.js";

export {
  getDefaultUiL10nStore,
  setDefaultUiL10nStore,
  trUiText,
  type SupportedUiLocale,
} from "./ui_text.js";

export {
  LOCALE_CHANGE_EVENT,
  dispatchLocaleChange,
  dispatchLocaleChangeSync,
  getLocaleRevision,
  getSharedL10nStore,
  normalizeLocaleCode,
  peekSharedL10nStore,
  resetSharedL10nStore,
  setSharedL10nStore,
  subscribeLocaleChange,
  type DispatchLocaleOptions,
  type LocaleChangeDetail,
  type UnifiedLocaleListener,
} from "./locale_dispatch.js";

export {
  formatPlural,
  formatPluralUnit,
  formatSeasonCount,
  formatSeasonsAway,
  formatTenureDuration,
  formatYearCount,
  getPluralFormIndex,
  selectPluralTemplate,
  type PluralTemplateSet,
  type PluralUnitKey,
} from "./plural.js";
