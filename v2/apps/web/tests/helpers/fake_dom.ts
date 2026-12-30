/**
 * Just enough DOM for `react-dom/client` to mount hooks and simple trees under `node --test`
 * (no jsdom in this workspace): elements, text, attributes, inert events, MutationObserver no-op.
 */

import type { ReactNode } from "react";

type Bag = Record<string, unknown>;

class FakeEvents {
  private readonly handlers = new Map<string, Set<(ev: unknown) => void>>();
  addEventListener(type: string, fn: (ev: unknown) => void): void {
    this.handlers.set(type, (this.handlers.get(type) ?? new Set()).add(fn));
  }
  removeEventListener(type: string, fn: (ev: unknown) => void): void { this.handlers.get(type)?.delete(fn); }
  dispatchEvent(ev: { readonly type: string }): boolean {
    for (const fn of [...(this.handlers.get(ev.type) ?? [])]) fn(ev);
    return true;
  }
}

class FakeNode extends FakeEvents {
  childNodes: FakeNode[] = [];
  parentNode: FakeNode | null = null;
  readonly dataset: Bag = {};
  /** Fixed layout box (one Character Finder row high) so virtualized lists render without re-measuring. */
  readonly offsetWidth = 800;
  readonly offsetHeight = 48;
  readonly clientHeight = 48;
  readonly scrollHeight = 1_000_000;
  scrollTop = 0;
  readonly style: Bag = { setProperty: () => undefined, removeProperty: () => undefined };
  readonly attributes = new Map<string, string>();
  readonly nodeType: number;
  readonly nodeName: string;
  nodeValue: string | null;
  readonly namespaceURI = "http://www.w3.org/1999/xhtml";
  constructor(nodeType: number, nodeName: string, nodeValue: string | null = null) {
    super();
    this.nodeType = nodeType;
    this.nodeName = nodeName;
    this.nodeValue = nodeValue;
  }
  get tagName(): string { return this.nodeName; }
  get ownerDocument(): FakeDocument { return fakeDocument; }
  get firstChild(): FakeNode | null { return this.childNodes[0] ?? null; }
  get lastChild(): FakeNode | null { return this.childNodes.at(-1) ?? null; }
  get nextSibling(): FakeNode | null {
    const siblings = this.parentNode?.childNodes ?? [];
    return siblings[siblings.indexOf(this) + 1] ?? null;
  }
  get textContent(): string { return this.nodeValue ?? this.childNodes.map((c) => c.textContent).join(""); }
  set textContent(value: string) { this.childNodes = value === "" ? [] : [new FakeNode(3, "#text", value)]; }
  /** `<select>` options, which React reads to apply the selected value. */
  get options(): readonly FakeNode[] {
    return this.childNodes.flatMap((c) => (c.nodeName === "OPTION" ? [c] : c.options));
  }
  appendChild(child: FakeNode): FakeNode { return this.insertBefore(child, null); }
  insertBefore(child: FakeNode, before: FakeNode | null): FakeNode {
    child.parentNode?.removeChild(child);
    const at = before === null ? this.childNodes.length : this.childNodes.indexOf(before);
    this.childNodes.splice(at, 0, child);
    child.parentNode = this;
    return child;
  }
  removeChild(child: FakeNode): FakeNode {
    this.childNodes = this.childNodes.filter((c) => c !== child);
    child.parentNode = null;
    return child;
  }
  remove(): void { this.parentNode?.removeChild(this); }
  setAttribute(name: string, value: string): void { this.attributes.set(name, String(value)); }
  removeAttribute(name: string): void { this.attributes.delete(name); }
  getAttribute(name: string): string | null { return this.attributes.get(name) ?? null; }
  hasAttribute(name: string): boolean { return this.attributes.has(name); }
  contains(other: FakeNode | null): boolean {
    for (let n = other; n !== null; n = n.parentNode) if (n === this) return true;
    return false;
  }
  /** First node in tree order (this one included) carrying `name`, optionally with exactly `value`. */
  findByAttribute(name: string, value?: string): FakeNode | null {
    if (value === undefined ? this.attributes.has(name) : this.attributes.get(name) === value) return this;
    for (const child of this.childNodes) {
      const hit = child.findByAttribute(name, value);
      if (hit !== null) return hit;
    }
    return null;
  }
  /** Only the shell's locale lookup is supported; every other selector finds nothing. */
  querySelector(selector = ""): FakeNode | null {
    return selector === "[data-locale]" ? this.findByAttribute("data-locale") : null;
  }
  querySelectorAll(): readonly FakeNode[] { return []; }
  closest(): null { return null; }
  focus(): void {}
  /** No drawing: canvas code sees a browser without a 2D context. */
  getContext(): null { return null; }
  getBoundingClientRect(): Bag { return { left: 0, top: 0, right: 0, bottom: 0, width: 0, height: 0 }; }
}

class FakeDocument extends FakeNode {
  readonly documentElement = new FakeNode(1, "HTML");
  readonly body = new FakeNode(1, "BODY");
  readonly activeElement = null;
  constructor() {
    super(9, "#document");
    this.documentElement.childNodes = [this.body];
    this.childNodes = [this.documentElement];
  }
  get defaultView(): unknown { return globalThis; }
  createElement(tag: string): FakeNode { return new FakeNode(1, tag.toUpperCase()); }
  createElementNS(_ns: string, tag: string): FakeNode { return new FakeNode(1, tag); }
  createTextNode(text: string): FakeNode { return new FakeNode(3, "#text", text); }
  createComment(text: string): FakeNode { return new FakeNode(8, "#comment", text); }
}

const fakeDocument = new FakeDocument();

class InertObserver { observe(): void {} unobserve(): void {} disconnect(): void {} }
class FakeImage extends FakeNode { constructor() { super(1, "IMG"); } }

/** Installs the globals React and the shell read. Call before importing `react-dom/client`. */
export function installFakeDom(): void {
  const windowEvents = new FakeEvents();
  const globals: Bag = {
    window: globalThis, document: fakeDocument, innerWidth: 1920, innerHeight: 1080, devicePixelRatio: 1,
    location: { search: "", href: "http://localhost/" },
    HTMLElement: FakeNode, HTMLIFrameElement: class {}, Element: FakeNode, Node: FakeNode, Image: FakeImage,
    MutationObserver: InertObserver, ResizeObserver: InertObserver, IntersectionObserver: InertObserver,
    addEventListener: windowEvents.addEventListener.bind(windowEvents),
    removeEventListener: windowEvents.removeEventListener.bind(windowEvents),
    dispatchEvent: windowEvents.dispatchEvent.bind(windowEvents),
    matchMedia: () => ({ matches: false, addEventListener: () => undefined, removeEventListener: () => undefined }),
    requestAnimationFrame: (cb: (ms: number) => void) => setTimeout(() => cb(Date.now()), 16),
    cancelAnimationFrame: (id: ReturnType<typeof setTimeout>) => clearTimeout(id),
    IS_REACT_ACT_ENVIRONMENT: false,
  };
  for (const [name, value] of Object.entries(globals)) {
    Object.defineProperty(globalThis, name, { value, configurable: true, writable: true });
  }
}

export interface MountedTree {
  readonly render: (node: ReactNode) => void;
  readonly unmount: () => void;
  readonly text: () => string;
  readonly find: (testId: string) => FakeNode | null;
  /** Calls the React `onClick` of the element with this `data-testid`. */
  readonly click: (testId: string) => void;
}

/** Mounts a React tree under `document.body`. */
export async function mountTree(node: ReactNode): Promise<MountedTree> {
  const { createRoot } = await import("react-dom/client");
  const container = fakeDocument.createElement("div");
  fakeDocument.body.appendChild(container);
  const root = createRoot(container as never);
  root.render(node);
  return {
    render: (next) => root.render(next),
    unmount: () => {
      root.unmount();
      container.parentNode?.removeChild(container);
    },
    text: () => container.textContent,
    find: (testId) => container.findByAttribute("data-testid", testId),
    click: (testId) => fire(container, testId, "onClick", {}),
  };
}

function fire(root: FakeNode, testId: string, handler: "onClick" | "onChange", ev: unknown): void {
  const target = root.findByAttribute("data-testid", testId);
  const propsKey = Object.keys(target ?? {}).find((key) => key.startsWith("__reactProps$"));
  if (target === null || propsKey === undefined) throw new Error(`nothing to ${handler === "onClick" ? "click" : "change"} at ${testId}`);
  const props = Reflect.get(target, propsKey) as Partial<Record<typeof handler, (ev: unknown) => void>>;
  props[handler]?.(ev);
}

/** Lookups over the whole page, for content portalled out of the mounted tree. */
export const page = {
  find: (testId: string): FakeNode | null => fakeDocument.body.findByAttribute("data-testid", testId),
  text: (testId: string): string => page.find(testId)?.textContent ?? "",
  click: (testId: string): void => fire(fakeDocument.body, testId, "onClick", {}),
  /** Calls the React `onChange` of a `<select>` or `<input>` with this value. */
  change: (testId: string, value: string): void => fire(fakeDocument.body, testId, "onChange", { target: { value }, currentTarget: { value } }),
};

/** Polls until `ready()` holds; fails with `what` after `ms`. */
export async function until(ready: () => boolean, what: string, ms = 5_000): Promise<void> {
  const deadline = Date.now() + ms;
  while (!ready()) {
    if (Date.now() > deadline) throw new Error(`timed out waiting for ${what}`);
    await new Promise((resolve) => setTimeout(resolve, 5));
  }
}

/** Lets pending effects, microtasks and short timers run (used before asserting that nothing happened). */
export async function settle(ms = 60): Promise<void> {
  await new Promise((resolve) => setTimeout(resolve, ms));
}
