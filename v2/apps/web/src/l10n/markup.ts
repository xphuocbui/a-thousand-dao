/**
 * Pure zero-DOM safe AST parser for game localization markup.
 *
 * Parses `[[key|shown]]`, `[[key]]` wiki/tooltip links and `[i]...[/i]` italic
 * emphasis into immutable discriminated-union AST nodes suitable for direct
 * React rendering with zero `dangerouslySetInnerHTML`. Unmatched brackets or
 * HTML tags (e.g. `<script>`) remain literal plain-text nodes.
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

export type MarkupNode = MarkupTextNode | MarkupLinkNode | MarkupItalicNode;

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
 * Handles `[[key|shown]]`, `[[key]]`, and `[i]...[/i]` (including links inside `[i]...[/i]`).
 */
export function parseMarkup(input: string): readonly MarkupNode[] {
  if (input.length === 0) {
    return [];
  }
  const out: MarkupNode[] = [];
  let i = 0;

  while (i < input.length) {
    const ch = input.charCodeAt(i);
    if (ch !== 0x5b /* '[' */) {
      const nextBracket = input.indexOf("[", i + 1);
      if (nextBracket < 0) {
        pushText(out, input.slice(i));
        break;
      }
      pushText(out, input.slice(i, nextBracket));
      i = nextBracket;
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
    } else {
      out += flattenMarkup(node.children);
    }
  }
  return out;
}

/** Strips `[[key|shown]]` and `[i]...[/i]` markup down to visible display text. */
export function stripMarkup(input: string): string {
  return flattenMarkup(parseMarkup(input));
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
