#!/usr/bin/env node
/* global console, process */
/**
 * Deterministic post-export `.js` extension rewriter for `ts-rs` generated `.ts` files.
 *
 * `ts-rs` emits extensionless relative imports (`import type { Foo } from "./Foo";`),
 * which fail under TypeScript `NodeNext` (`apps/desktop/tsconfig.json`). This script:
 * 1. Normalizes all generated `.ts` files under `src/generated/` to strict LF (`\n`).
 * 2. Rewrites relative extensionless `./...` and `../...` specifiers to `.js`.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const generatedDir = path.resolve(__dirname, "..", "src", "generated");

const RELATIVE_IMPORT_RE =
  /(\b(?:import|export)\b[^"']*?\bfrom\s*)(["'])(\.\.?\/[^"']+?)(\2)/g;

function rewriteSpecifier(spec) {
  if (
    spec.endsWith(".js") ||
    spec.endsWith(".mjs") ||
    spec.endsWith(".cjs") ||
    spec.endsWith(".json")
  ) {
    return spec;
  }
  return `${spec}.js`;
}

function walkTsFiles(dir, out) {
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  entries.sort((a, b) => a.name.localeCompare(b.name));
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkTsFiles(full, out);
    } else if (entry.isFile() && entry.name.endsWith(".ts")) {
      out.push(full);
    }
  }
}

if (!fs.existsSync(generatedDir)) {
  console.error(`fix_generated_extensions: directory not found: ${generatedDir}`);
  process.exit(1);
}

const files = [];
walkTsFiles(generatedDir, files);

let touched = 0;
let rewrittenImports = 0;

for (const filePath of files) {
  const raw = fs.readFileSync(filePath, "utf8");
  const normalized = raw.replace(/\r\n/g, "\n").replace(/\r/g, "\n");
  const updated = normalized.replace(
    RELATIVE_IMPORT_RE,
    (match, prefix, quote, spec, closeQuote) => {
      const nextSpec = rewriteSpecifier(spec);
      if (nextSpec !== spec) {
        rewrittenImports += 1;
      }
      return `${prefix}${quote}${nextSpec}${closeQuote}`;
    },
  );
  if (updated !== raw) {
    fs.writeFileSync(filePath, updated, "utf8");
    touched += 1;
  }
}

console.log(
  `fix_generated_extensions: scanned ${files.length} files, updated ${touched}, rewrote ${rewrittenImports} imports.`,
);
