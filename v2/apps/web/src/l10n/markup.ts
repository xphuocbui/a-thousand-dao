/**
 * Pure zero-DOM safe AST parser for game localization markup.
 *
 * Parses `[[key|shown]]`, `[[key]]` wiki/tooltip links, `[i]...[/i]` italic
 * emphasis, `{sym:id}` / `{sym_id}` inline symbol tokens, and safe v1
 * `[img ...]...[/img]` tags into immutable discriminated-union AST nodes
 * suitable for direct React rendering with zero `dangerouslySetInnerHTML`.
 * Unmatched brackets, unsafe URLs, or HTML tags (e.g. `<script>`) remain
 * literal plain-text nodes.
 */

export interface MarkupTextNode {
  readonly kind: "text";
  readonly text: string;
}

export interface MarkupLinkNode {
  readonly kind: "link";
  readonly key: string;
  readonly shown: string;
}

export interface MarkupItalicNode {
  readonly kind: "italic";
  readonly children: readonly MarkupNode[];
}

export interface MarkupSymbolNode {
  readonly kind: "symbol";
  /** Canonical symbol ID (e.g. `"sym_hp"`, `"elem:hoa"`, `"linh_thach"`) or normalized `/assets/...` icon path. */
  readonly id: string;
  /** Present when parsed from a v1 `[img]...[/img]` tag with an explicit `/assets/` path. */
  readonly src?: string;
  /**
   * Transitional compatibility fields (`""`) so callers not yet updated to branch
   * on `node.kind === "symbol"` still pass strict TypeScript checks without unsafe casts.
   */
  readonly key: string;
  readonly shown: string;
}

export type MarkupNode =
  | MarkupTextNode
  | MarkupLinkNode
  | MarkupItalicNode
  | MarkupSymbolNode;

const SYMBOL_ID_RE = /^[A-Za-z0-9_:-]+$/;
const SAFE_IMG_ASSET_RE = /^(?:res:\/\/assets\/|\/assets\/)[A-Za-z0-9_./-]+\.(?:png|webp|svg|jpg|jpeg)$/i;

function pushText(out: MarkupNode[], text: string): void {
  if (text.length === 0) {
    return;
  }
  const prev = out[out.length - 1];
  if (prev !== undefined && prev.kind === "text") {
    out[out.length - 1] = { kind: "text", text: prev.text + text };
  } else {
    out.push({ kind: "text", text });
  }
}

function parseLinkAt(
  input: string,
  start: number,
): { node: MarkupLinkNode; nextIndex: number } | null {
  if (input.charCodeAt(start) !== 0x5b || input.charCodeAt(start + 1) !== 0x5b) {
    return null;
  }
  const closeIdx = input.indexOf("]]", start + 2);
  if (closeIdx < 0) {
    return null;
  }
  const inner = input.slice(start + 2, closeIdx);
  if (inner.length === 0 || inner.includes("\n") || inner.includes("[")) {
    return null;
  }
  const pipeIdx = inner.indexOf("|");
  if (pipeIdx === 0) {
    return null;
  }
  if (pipeIdx < 0) {
    const key = inner.trim();
    if (key.length === 0) {
      return null;
    }
    return {
      node: { kind: "link", key, shown: key },
      nextIndex: closeIdx + 2,
    };
  }
  const key = inner.slice(0, pipeIdx).trim();
  const shown = inner.slice(pipeIdx + 1);
  if (key.length === 0) {
    return null;
  }
  return {
    node: { kind: "link", key, shown: shown.length > 0 ? shown : key },
    nextIndex: closeIdx + 2,
  };
}

function parseBraceSymbolAt(
  input: string,
  start: number,
): { node: MarkupSymbolNode; nextIndex: number } | null {
  if (input.charCodeAt(start) !== 0x7b /* '{' */) {
    return null;
  }
  const closeIdx = input.indexOf("}", start + 1);
  if (closeIdx < 0) {
    return null;
  }
  const inner = input.slice(start + 1, closeIdx);
  if (inner.length === 0 || inner.includes("{") || inner.includes("\n")) {
    return null;
  }
  if (inner.startsWith("sym:")) {
    const id = inner.slice(4).trim();
    if (id.length === 0 || !SYMBOL_ID_RE.test(id)) {
      return null;
    }
    return {
      node: { kind: "symbol", id, key: "", shown: "" },
      nextIndex: closeIdx + 1,
    };
  }
  if (inner.startsWith("sym_")) {
    const suffix = inner.slice(4);
    if (suffix.length === 0 || !/^[A-Za-z0-9_]+$/.test(suffix)) {
      return null;
    }
    return {
      node: { kind: "symbol", id: inner, key: "", shown: "" },
      nextIndex: closeIdx + 1,
    };
  }
  return null;
}

function parseImgTagAt(
  input: string,
  start: number,
): { node: MarkupSymbolNode; nextIndex: number } | null {
  if (!input.startsWith("[img", start)) {
    return null;
  }
  const afterTag = input.charAt(start + 4);
  if (afterTag !== "]" && afterTag !== " " && afterTag !== "=") {
    return null;
  }
  const openEnd = input.indexOf("]", start + 4);
  if (openEnd < 0) {
    return null;
  }
  const attrs = input.slice(start + 4, openEnd);
  if (attrs.includes("[") || attrs.includes("\n")) {
    return null;
  }
  const closeIdx = input.indexOf("[/img]", openEnd + 1);
  if (closeIdx < 0) {
    return null;
  }
  const rawBody = input.slice(openEnd + 1, closeIdx).trim();
  if (rawBody.length === 0 || rawBody.includes("..") || rawBody.includes("[") || rawBody.includes("\n")) {
    return null;
  }
  if (SAFE_IMG_ASSET_RE.test(rawBody)) {
    const normalizedSrc = rawBody.startsWith("res://assets/")
      ? `/assets/${rawBody.slice("res://assets/".length)}`
      : rawBody;
    return {
      node: { kind: "symbol", id: normalizedSrc, src: normalizedSrc, key: "", shown: "" },
      nextIndex: closeIdx + 6,
    };
  }
  if (SYMBOL_ID_RE.test(rawBody)) {
    return {
      node: { kind: "symbol", id: rawBody, key: "", shown: "" },
      nextIndex: closeIdx + 6,
    };
  }
  return null;
}

function findMatchingItalicClose(input: string, contentStart: number): number {
  let depth = 1;
  let i = contentStart;
  while (i < input.length) {
    if (input.startsWith("[[", i)) {
      const link = parseLinkAt(input, i);
      if (link !== null) {
        i = link.nextIndex;
        continue;
      }
    }
    if (input.startsWith("[img", i)) {
      const img = parseImgTagAt(input, i);
      if (img !== null) {
        i = img.nextIndex;
        continue;
      }
    }
    if (input.startsWith("[i]", i)) {
      depth += 1;
      i += 3;
      continue;
    }
    if (input.startsWith("[/i]", i)) {
      depth -= 1;
      if (depth === 0) {
        return i;
      }
      i += 4;
      continue;
    }
    i += 1;
  }
  return -1;
}

/**
 * Parses inline localization markup into a safe AST array.
 * Handles `[[key|shown]]`, `[[key]]`, `[i]...[/i]`, `{sym:id}`, `{sym_id}`,
 * and safe `[img ...]...[/img]` tokens (including nesting inside `[i]...[/i]`).
 */
export function parseMarkup(input: string): readonly MarkupNode[] {
  if (input.length === 0) {
    return [];
  }
  const out: MarkupNode[] = [];
  let i = 0;

  while (i < input.length) {
    const ch = input.charCodeAt(i);
    if (ch !== 0x5b /* '[' */ && ch !== 0x7b /* '{' */) {
      const nextBracket = input.indexOf("[", i + 1);
      const nextBrace = input.indexOf("{", i + 1);
      let nextSpecial: number;
      if (nextBracket >= 0 && nextBrace >= 0) {
        nextSpecial = Math.min(nextBracket, nextBrace);
      } else {
        nextSpecial = nextBracket >= 0 ? nextBracket : nextBrace;
      }
      if (nextSpecial < 0) {
        pushText(out, input.slice(i));
        break;
      }
      pushText(out, input.slice(i, nextSpecial));
      i = nextSpecial;
      continue;
    }

    if (ch === 0x7b /* '{' */) {
      const sym = parseBraceSymbolAt(input, i);
      if (sym !== null) {
        out.push(sym.node);
        i = sym.nextIndex;
        continue;
      }
      pushText(out, "{");
      i += 1;
      continue;
    }

    if (input.startsWith("[[", i)) {
      const link = parseLinkAt(input, i);
      if (link !== null) {
        out.push(link.node);
        i = link.nextIndex;
        continue;
      }
    }

    if (input.startsWith("[img", i)) {
      const img = parseImgTagAt(input, i);
      if (img !== null) {
        out.push(img.node);
        i = img.nextIndex;
        continue;
      }
    }

    if (input.startsWith("[i]", i)) {
      const closeIdx = findMatchingItalicClose(input, i + 3);
      if (closeIdx >= 0) {
        const inner = input.slice(i + 3, closeIdx);
        out.push({
          kind: "italic",
          children: parseMarkup(inner),
        });
        i = closeIdx + 4;
        continue;
      }
    }

    pushText(out, "[");
    i += 1;
  }

  return out;
}

/** Flattens parsed markup AST nodes into accessible plain display text. */
export function flattenMarkup(nodes: readonly MarkupNode[]): string {
  let out = "";
  for (const node of nodes) {
    if (node.kind === "text") {
      out += node.text;
    } else if (node.kind === "link") {
      out += node.shown;
    } else if (node.kind === "italic") {
      out += flattenMarkup(node.children);
    }
    // `symbol` nodes are purely visual icons and flatten to empty string.
  }
  return out;
}

/**
 * Strips `[[key|shown]]`, `[[key]]`, `[i]...[/i]`, `{sym:...}`, `{sym_...}`,
 * and `[img]...[/img]` markup down to clean visible display text.
 */
export function stripMarkup(input: string): string {
  if (input.length === 0) {
    return "";
  }
  const nodes = parseMarkup(input);
  let hasSymbol = false;
  let out = "";
  const appendFlat = (list: readonly MarkupNode[]): void => {
    for (const node of list) {
      if (node.kind === "text") {
        out += node.text;
      } else if (node.kind === "link") {
        // Recursively strip any nested inline tokens inside `shown` (e.g. `{sym:...}`).
        out += stripMarkup(node.shown);
      } else if (node.kind === "italic") {
        appendFlat(node.children);
      } else {
        hasSymbol = true;
      }
    }
  };
  appendFlat(nodes);
  return hasSymbol ? out.replace(/[ \t]{2,}/g, " ").trim() : out;
}

/** Extracts all `[[key|shown]]` / `[[key]]` link nodes in document order. */
export function extractMarkupLinks(
  nodes: readonly MarkupNode[],
): readonly MarkupLinkNode[] {
  const links: MarkupLinkNode[] = [];
  for (const node of nodes) {
    if (node.kind === "link") {
      links.push(node);
    } else if (node.kind === "italic") {
      links.push(...extractMarkupLinks(node.children));
    }
  }
  return links;
}
